#!/usr/bin/env python3
"""
MeowTok Patcher (CLI & Library) — Patch any decrypted TikTok .ipa with MeowTok by m3owmeres.
Works on Windows, macOS, and Linux using only Python 3 standard library.

Copyright (C) 2026 m3owmeres (@m3owmeres). GNU GPL v3.
"""

import argparse
import hashlib
import http.client
import ipaddress
import json
import os
import plistlib
import re
import shutil
import socket
import ssl
import stat
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path
from typing import Callable, Dict, List, Optional, Tuple

from macho_inject import inject_dylib, inspect_macho

DEFAULT_GITHUB_REPO = "MrNoCat/MeowTok"
DEFAULT_DISPLAY_NAME = "MeowTok"
DEFAULT_BUNDLE_ID = "com.zhiliaoapp.musically"

STORED_EXTS = {
    ".png", ".jpg", ".jpeg", ".gif", ".webp", ".heic", ".mp3", ".mp4",
    ".m4a", ".mov", ".aac", ".ogg", ".zip", ".gz", ".xz", ".bz2", ".zst",
}


def _log(cb: Optional[Callable[[str], None]], msg: str) -> None:
    if cb:
        cb(msg)
    else:
        print(msg, flush=True)


def inspect_ipa(ipa_path: str) -> Dict[str, Optional[str]]:
    """Read basic metadata from Payload/*.app/Info.plist without full extraction."""
    with zipfile.ZipFile(ipa_path, "r") as zf:
        app_plist = None
        names = zf.namelist()
        if len(names) > MAX_ZIP_FILES:
            raise ValueError("Archive exceeds maximum allowed entry count")
        for name in names:
            parts = name.split("/")
            if len(parts) == 3 and parts[0] == "Payload" and parts[1].endswith(".app") and parts[2] == "Info.plist":
                app_plist = name
                break
        if not app_plist:
            raise ValueError("Not a valid IPA: Payload/*.app/Info.plist not found")
        with zf.open(app_plist, "r") as pf:
            raw = pf.read(MAX_PLIST_BYTES + 1)
        if len(raw) > MAX_PLIST_BYTES:
            raise ValueError("Info.plist exceeds maximum allowed size")
        plist = plistlib.loads(raw)
        return {
            "app_dir": app_plist.rsplit("/", 1)[0],
            "bundle_id": plist.get("CFBundleIdentifier"),
            "version": plist.get("CFBundleShortVersionString"),
            "build": plist.get("CFBundleVersion"),
            "display_name": plist.get("CFBundleDisplayName") or plist.get("CFBundleName"),
            "executable": plist.get("CFBundleExecutable"),
        }


_SAFE_REPO_RE = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")
MAX_DOWNLOAD_BYTES = 1536 * 1024 * 1024  # 1.5 GiB
MAX_ZIP_FILES = 50000
MAX_ZIP_ENTRY_BYTES = 1024 * 1024 * 1024  # 1 GiB per file
MAX_ZIP_BYTES = 4 * 1024 * 1024 * 1024    # 4 GiB total
MAX_PLIST_BYTES = 10 * 1024 * 1024        # 10 MiB
MAX_EXE_BYTES = 512 * 1024 * 1024         # 512 MiB


def _validate_github_repo(repo: str) -> str:
    if not isinstance(repo, str) or not _SAFE_REPO_RE.match(repo) or ".." in repo:
        raise ValueError(f"Invalid GitHub repository identifier: {repo!r}")
    return repo


def _validate_https_url_with_ips(url: str) -> Tuple[str, List[str]]:
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme.lower() != "https":
        raise ValueError(f"Refusing non-HTTPS URL scheme: {parsed.scheme!r}")
    if parsed.username or parsed.password:
        raise ValueError("URL credentials are not allowed")
    host = (parsed.hostname or "").strip().lower()
    if not host or host in ("localhost",) or host.endswith((".localhost", ".local", ".internal")):
        raise ValueError(f"Refusing local/private host: {host!r}")
    # Resolve host and require globally routable IPs (blocks loopback, RFC1918, link-local, CGNAT 100.64/10, multicast, etc.)
    try:
        infos = socket.getaddrinfo(host, parsed.port or 443, type=socket.SOCK_STREAM)
    except OSError as e:
        raise RuntimeError(f"DNS lookup failed for {host}: {e}") from e
    if not infos:
        raise RuntimeError(f"No DNS records resolved for {host}")
    pinned_ips: List[str] = []
    for _fam, _type, _proto, _canon, sockaddr in infos:
        ip = ipaddress.ip_address(sockaddr[0])
        ip_check = getattr(ip, "ipv4_mapped", None) or ip
        if (
            not ip_check.is_global
            or ip_check.is_multicast
            or ip_check.is_private
            or ip_check.is_loopback
            or ip_check.is_link_local
            or ip_check.is_reserved
            or ip_check.is_unspecified
        ):
            raise ValueError(f"Refusing non-global IP address for {host}: {ip}")
        ip_s = str(ip)
        if ip_s not in pinned_ips:
            pinned_ips.append(ip_s)
    if not pinned_ips:
        raise RuntimeError(f"No valid global IP addresses resolved for {host}")
    return url, pinned_ips


def _validate_https_url_with_ip(url: str) -> Tuple[str, str]:
    validated, ips = _validate_https_url_with_ips(url)
    return validated, ips[0]


def _validate_https_url(url: str) -> str:
    validated, _ips = _validate_https_url_with_ips(url)
    return validated


class _PinnedHTTPSConnection(http.client.HTTPSConnection):
    def __init__(self, host, port=None, *, pinned_ips: Optional[List[str]] = None, **kwargs):
        super().__init__(host, port=port, **kwargs)
        self._pinned_ips = pinned_ips or []

    def connect(self):
        targets = self._pinned_ips if self._pinned_ips else [self.host]
        last_err: Optional[OSError] = None
        sock = None
        for target_host in targets:
            try:
                sock = socket.create_connection((target_host, self.port), self.timeout, self.source_address)
                break
            except OSError as e:
                last_err = e
        if sock is None:
            raise last_err or OSError(f"Failed to connect to {self.host}")
        if self._tunnel_host:
            self.sock = sock
            self._tunnel()
        self.sock = self._context.wrap_socket(sock, server_hostname=self.host)


class _PinnedHTTPSHandler(urllib.request.HTTPSHandler):
    def __init__(self, pinned_ips: Dict[str, List[str]]):
        super().__init__(context=ssl.create_default_context())
        self._pinned_ips = pinned_ips

    def https_open(self, req):
        parsed = urllib.parse.urlparse(req.full_url)
        host = (parsed.hostname or "").strip().lower()
        pinned = self._pinned_ips.get(host)

        def _factory(h, **kw):
            return _PinnedHTTPSConnection(h, pinned_ips=pinned, **kw)

        return self.do_open(_factory, req)


class _SafeRedirectHandler(urllib.request.HTTPRedirectHandler):
    def __init__(self, pinned_ips: Dict[str, List[str]]):
        super().__init__()
        self._pinned_ips = pinned_ips

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        _url, ips = _validate_https_url_with_ips(newurl)
        host = (urllib.parse.urlparse(newurl).hostname or "").strip().lower()
        self._pinned_ips[host] = ips
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def _safe_urlopen(req: urllib.request.Request, timeout: int):
    _url, ips = _validate_https_url_with_ips(req.full_url)
    host = (urllib.parse.urlparse(req.full_url).hostname or "").strip().lower()
    pinned_ips = {host: ips}
    opener = urllib.request.build_opener(
        urllib.request.ProxyHandler({}),
        _PinnedHTTPSHandler(pinned_ips),
        _SafeRedirectHandler(pinned_ips),
    )
    return opener.open(req, timeout=timeout)


def fetch_github_releases(repo: str = DEFAULT_GITHUB_REPO) -> List[dict]:
    repo = _validate_github_repo(repo)
    url = f"https://api.github.com/repos/{repo}/releases"
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": "MeowTok-Patcher/1.0",
            "Accept": "application/vnd.github+json",
        },
    )
    try:
        with _safe_urlopen(req, timeout=25) as resp:
            raw = resp.read(4 * 1024 * 1024)
            return json.loads(raw.decode("utf-8"))
    except urllib.error.HTTPError as e:
        raise RuntimeError(f"GitHub API returned HTTP {e.code} for {repo}") from e
    except Exception as e:
        raise RuntimeError(f"Failed to contact GitHub ({repo}): {e}") from e


def pick_mod_asset(releases: List[dict]) -> Tuple[dict, dict]:
    for rel in releases:
        if rel.get("draft"):
            continue
        for asset in rel.get("assets", []):
            name = asset.get("name", "").lower()
            if (name.startswith("meowtok-mod") and name.endswith(".zip")) or name == "meowtok.dylib":
                return rel, asset
    raise RuntimeError("No meowtok-mod-*.zip or MeowTok.dylib asset found in GitHub Releases")


def download_file(
    url: str,
    dest_path: str,
    on_log: Optional[Callable[[str], None]] = None,
    on_progress: Optional[Callable[[int, int], None]] = None,
    expected_sha256: Optional[str] = None,
) -> str:
    _validate_https_url(url)
    req = urllib.request.Request(url, headers={"User-Agent": "MeowTok-Patcher/1.0"})
    _log(on_log, f"Downloading {url} ...")
    hasher = hashlib.sha256()
    try:
        with _safe_urlopen(req, timeout=60) as resp:
            try:
                total = int(resp.headers.get("Content-Length") or 0)
            except ValueError:
                total = 0
            if total < 0 or total > MAX_DOWNLOAD_BYTES:
                raise RuntimeError(f"File exceeds maximum allowed size ({total} bytes)")
            received = 0
            with open(dest_path, "wb") as out:
                while True:
                    chunk = resp.read(256 * 1024)
                    if not chunk:
                        break
                    received += len(chunk)
                    if received > MAX_DOWNLOAD_BYTES:
                        raise RuntimeError("Download exceeded maximum allowed size")
                    out.write(chunk)
                    hasher.update(chunk)
                    if on_progress:
                        on_progress(received, total)
    except Exception:
        if os.path.exists(dest_path):
            try:
                os.remove(dest_path)
            except OSError:
                pass
        raise
    if expected_sha256:
        actual = hasher.hexdigest().lower()
        if actual != expected_sha256.lower():
            os.remove(dest_path)
            raise RuntimeError(f"SHA-256 mismatch: expected {expected_sha256}, got {actual}")
    return dest_path


def _extract_zip_preserve_perms(zip_path: str, dest_dir: str) -> None:
    root = os.path.realpath(dest_dir)
    extracted_files = 0
    extracted_bytes = 0
    compressed_bytes = 0
    with zipfile.ZipFile(zip_path, "r") as zf:
        for info in zf.infolist():
            extracted_files += 1
            if extracted_files > MAX_ZIP_FILES:
                raise ValueError("Archive exceeds maximum allowed entry count")
            # Reject symlinks inside untrusted archives
            unix_mode = (info.external_attr >> 16) & 0xFFFF
            if stat.S_ISLNK(unix_mode):
                raise ValueError(f"Refusing symlink inside archive: {info.filename}")
            fname = info.filename
            if not fname or "\x00" in fname or "\\" in fname or fname.startswith("/"):
                raise ValueError(f"Unsafe zip path: {fname!r}")
            parts = [p for p in fname.split("/") if p]
            if any(p in (".", "..") for p in parts) or any(":" in p for p in parts):
                raise ValueError(f"Unsafe zip path: {fname!r}")
            if info.file_size > MAX_ZIP_ENTRY_BYTES:
                raise ValueError(f"Archive entry exceeds single-file size limit: {fname}")
            target = os.path.realpath(os.path.join(root, *parts)) if parts else root
            if os.path.commonpath([root, target]) != root:
                raise ValueError(f"Unsafe zip path: {fname}")
            if info.is_dir():
                if target != root:
                    os.makedirs(target, exist_ok=True)
            else:
                if target == root:
                    raise ValueError(f"Unsafe zip file path targeting root: {fname!r}")
                os.makedirs(os.path.dirname(target), exist_ok=True)
                eff_comp = max(1, int(info.compress_size)) if info.compress_type != zipfile.ZIP_STORED else int(info.compress_size)
                compressed_bytes += max(1, int(info.compress_size))
                entry_bytes = 0
                with zf.open(info, "r") as src, open(target, "wb") as dst:
                    while True:
                        buf = src.read(1024 * 1024)
                        if not buf:
                            break
                        entry_bytes += len(buf)
                        extracted_bytes += len(buf)
                        if entry_bytes > MAX_ZIP_ENTRY_BYTES:
                            raise ValueError("Archive entry exceeds single-file uncompressed limit")
                        if extracted_bytes > MAX_ZIP_BYTES:
                            raise ValueError("Archive exceeds maximum uncompressed size limit")
                        if eff_comp > 0 and entry_bytes > (16 * 1024 * 1024) and (entry_bytes / eff_comp) > 100:
                            raise ValueError("Archive entry has suspicious compression ratio (possible Zip Bomb)")
                        if extracted_bytes > (64 * 1024 * 1024) and (extracted_bytes / compressed_bytes) > 100:
                            raise ValueError("Archive aggregate compression ratio exceeds limit (possible Zip Bomb)")
                        dst.write(buf)
                if unix_mode and os.name != "nt":
                    try:
                        os.chmod(target, unix_mode & 0o777)
                    except OSError:
                        pass


def _pack_ipa(payload_parent: str, output_ipa: str, on_progress: Optional[Callable[[int, int], None]] = None) -> None:
    all_files: List[Tuple[str, str]] = []
    total_bytes = 0
    for dp, _dns, fns in os.walk(os.path.join(payload_parent, "Payload")):
        for fn in fns:
            full = os.path.join(dp, fn)
            rel = os.path.relpath(full, payload_parent).replace("\\", "/")
            all_files.append((full, rel))
            total_bytes += os.path.getsize(full)

    out_dir = os.path.dirname(os.path.abspath(output_ipa))
    os.makedirs(out_dir, exist_ok=True)
    fd, tmp_ipa = tempfile.mkstemp(prefix=".meowtok_pack_", suffix=".ipa", dir=out_dir)
    os.close(fd)
    written = 0
    try:
        with zipfile.ZipFile(tmp_ipa, "w", allowZip64=True) as zf:
            for full, rel in all_files:
                ext = os.path.splitext(rel)[1].lower()
                comp = zipfile.ZIP_STORED if ext in STORED_EXTS else zipfile.ZIP_DEFLATED
                zi = zipfile.ZipInfo(rel)
                zi.create_system = 3  # Unix
                # Detect Mach-O binary so iOS keeps executable bit (+x)
                is_exec = False
                try:
                    with open(full, "rb") as f:
                        head = f.read(4)
                    if head in (b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe", b"\xbe\xba\xfe\xca"):
                        is_exec = True
                except OSError:
                    pass
                mode = 0o100755 if is_exec else 0o100644
                zi.external_attr = (mode & 0xFFFF) << 16
                zi.compress_type = comp
                with open(full, "rb") as src, zf.open(zi, "w", force_zip64=True) as dst:
                    shutil.copyfileobj(src, dst, length=1024 * 1024)
                written += os.path.getsize(full)
                if on_progress and total_bytes > 0:
                    on_progress(written, total_bytes)
        os.replace(tmp_ipa, output_ipa)
    except Exception:
        try:
            os.remove(tmp_ipa)
        except OSError:
            pass
        raise


def _apply_icons(app_dir: Path, plist: dict, icons_dir: Path) -> List[str]:
    if not icons_dir.is_dir():
        return []
    pngs = [f for f in os.listdir(icons_dir) if f.endswith(".png")]
    if not pngs:
        return []
    for f in pngs:
        shutil.copy2(icons_dir / f, app_dir / f)
    names = sorted({re.sub(r"(?:@[23]x)?\.png$", "", f) for f in pngs})
    alt = {
        n.replace("cld_icon_", ""): {"CFBundleIconFiles": [n], "UIPrerenderedIcon": False}
        for n in names
    }
    for key in ("CFBundleIcons", "CFBundleIcons~ipad"):
        plist.setdefault(key, {})["CFBundleAlternateIcons"] = alt
    return list(alt.keys())


def patch_ipa(
    ipa_path: str,
    mod_path: str,
    output_ipa: str,
    display_name: str = DEFAULT_DISPLAY_NAME,
    bundle_id: Optional[str] = None,
    strip_extensions: bool = True,
    display_version: Optional[str] = None,
    update_name: Optional[str] = None,
    icons_dir: Optional[str] = None,
    on_log: Optional[Callable[[str], None]] = None,
    on_progress: Optional[Callable[[str, int, int], None]] = None,
) -> Dict[str, object]:
    """
    Inject MeowTok mod (.zip package or raw .dylib) into a decrypted TikTok .ipa.
    """
    info = inspect_ipa(ipa_path)
    _log(on_log, f"[1/5] Input IPA: {info['display_name']} v{info['version']} ({info['bundle_id']})")

    work_dir = tempfile.mkdtemp(prefix="meowtok_patch_")
    try:
        ipa_stage = Path(work_dir) / "ipa"
        mod_stage = Path(work_dir) / "mod"
        ipa_stage.mkdir(parents=True, exist_ok=True)
        mod_stage.mkdir(parents=True, exist_ok=True)

        _log(on_log, "[2/5] Extracting TikTok IPA...")
        if on_progress:
            on_progress("extract", 0, 100)
        _extract_zip_preserve_perms(ipa_path, str(ipa_stage))
        if on_progress:
            on_progress("extract", 100, 100)

        payload_dir = ipa_stage / "Payload"
        apps = [p for p in payload_dir.iterdir() if p.suffix == ".app" and p.is_dir()]
        if not apps:
            raise ValueError("Payload/*.app directory not found after extraction")
        app_dir = apps[0]

        plist_path = app_dir / "Info.plist"
        if not plist_path.is_file() or plist_path.stat().st_size > MAX_PLIST_BYTES:
            raise ValueError("Info.plist missing or exceeds maximum allowed size")
        plist = plistlib.loads(plist_path.read_bytes())
        exe_name = plist.get("CFBundleExecutable")
        if (
            not isinstance(exe_name, str)
            or not exe_name
            or exe_name in (".", "..")
            or "/" in exe_name
            or "\\" in exe_name
            or "\x00" in exe_name
        ):
            raise ValueError(f"Unsafe CFBundleExecutable value: {exe_name!r}")
        exe_path = app_dir / exe_name
        app_real = os.path.realpath(str(app_dir))
        exe_real = os.path.realpath(str(exe_path))
        if not exe_real.startswith(app_real + os.sep) or exe_path.is_symlink() or not exe_path.is_file():
            raise ValueError(f"Main executable '{exe_name}' not found inside {app_dir.name}")

        # Prepare mod files
        _log(on_log, "[3/5] Injecting MeowTok dylib & resources...")
        if on_progress:
            on_progress("inject", 10, 100)

        frameworks_dir = app_dir / "Frameworks"
        frameworks_dir.mkdir(exist_ok=True)

        dylib_name = "MeowTok.dylib"
        mod_meta: dict = {}

        if mod_path.lower().endswith(".zip"):
            _extract_zip_preserve_perms(mod_path, str(mod_stage))
            mod_json_path = mod_stage / "mod.json"
            if mod_json_path.is_file():
                if mod_json_path.stat().st_size > MAX_PLIST_BYTES:
                    raise ValueError("mod.json exceeds maximum allowed size")
                mod_meta = json.loads(mod_json_path.read_text(encoding="utf-8"))
                dylib_name = os.path.basename(mod_meta.get("dylib", dylib_name))
            # Find dylib inside mod package, honoring mod.json["dylib"] first
            dylib_candidates = list(mod_stage.rglob("*.dylib"))
            if not dylib_candidates:
                raise ValueError("No .dylib found inside the mod package zip")
            expected_path = mod_stage / dylib_name
            if expected_path.is_file():
                dylib_src = expected_path
            else:
                matching = [p for p in dylib_candidates if p.name == dylib_name]
                dylib_src = matching[0] if matching else dylib_candidates[0]
            dylib_name = dylib_src.name
            shutil.copy2(dylib_src, frameworks_dir / dylib_name)
            _log(on_log, f"      Copied {dylib_name} -> Frameworks/")

            # Copy CydiaSubstrate.framework / ElleKit if included
            for fw in mod_stage.rglob("*.framework"):
                if fw.is_dir():
                    dst_fw = frameworks_dir / fw.name
                    if dst_fw.exists():
                        shutil.rmtree(dst_fw)
                    shutil.copytree(fw, dst_fw)
                    _log(on_log, f"      Copied {fw.name} -> Frameworks/")

            # Copy loose assets (png, ttf, jpg) from Bundle/ or resources/
            for asset_dir_name in ("Bundle", "resources"):
                res_dir = mod_stage / asset_dir_name
                if res_dir.is_dir():
                    for item in res_dir.rglob("*"):
                        if item.is_file():
                            rel_item = item.relative_to(res_dir)
                            dst_item = app_dir / rel_item
                            dst_item.parent.mkdir(parents=True, exist_ok=True)
                            shutil.copy2(item, dst_item)

            # Merge Info-additions.plist and Info-merge.plist if present
            def _deep_merge(dst_d: dict, src_d: dict) -> None:
                for mk, mv in src_d.items():
                    if isinstance(mv, dict) and isinstance(dst_d.get(mk), dict):
                        _deep_merge(dst_d[mk], mv)
                    else:
                        dst_d[mk] = mv

            for plist_extra_name in ("Info-additions.plist", "Info-merge.plist"):
                extra_p = mod_stage / plist_extra_name
                if extra_p.is_file() and extra_p.stat().st_size <= MAX_PLIST_BYTES:
                    extra_dict = plistlib.loads(extra_p.read_bytes())
                    if isinstance(extra_dict, dict):
                        _deep_merge(plist, extra_dict)

            # Copy icons if present in mod package
            if (mod_stage / "icons").is_dir():
                alt_icons = _apply_icons(app_dir, plist, mod_stage / "icons")
                if alt_icons:
                    _log(on_log, f"      Added {len(alt_icons)} alternate icons")
        elif mod_path.lower().endswith(".dylib"):
            dylib_name = os.path.basename(mod_path)
            shutil.copy2(mod_path, frameworks_dir / dylib_name)
            _log(on_log, f"      Copied {dylib_name} -> Frameworks/")
        else:
            raise ValueError("Mod file must be a .zip package (meowtok-mod-*.zip) or a .dylib file")

        if icons_dir and Path(icons_dir).is_dir():
            alt_icons = _apply_icons(app_dir, plist, Path(icons_dir))
            if alt_icons:
                _log(on_log, f"      Applied {len(alt_icons)} icons from {icons_dir}")

        # Inject LC_LOAD_WEAK_DYLIB into main Mach-O executable
        exe_path = app_dir / exe_name
        if exe_path.stat().st_size > MAX_EXE_BYTES:
            raise ValueError("Main executable exceeds maximum allowed size")
        exe_bytes = exe_path.read_bytes()
        patched_exe, actions = inject_dylib(
            exe_bytes,
            dylib_path=f"@rpath/{dylib_name}",
            rpath="@executable_path/Frameworks",
            weak=True,
        )
        exe_path.write_bytes(patched_exe)
        for act in actions:
            _log(on_log, f"      Mach-O ({exe_name}): {act}")

        if on_progress:
            on_progress("inject", 80, 100)

        # Strip extensions if requested (AltStore / SideStore / free Apple ID friendly)
        if strip_extensions:
            for ext_folder in ("PlugIns", "Extensions", "Watch"):
                p = app_dir / ext_folder
                if p.exists():
                    shutil.rmtree(p)
                    _log(on_log, f"      Removed {ext_folder}/ (free-cert friendly)")

        # Patch Info.plist
        _log(on_log, "[4/5] Updating Info.plist...")
        if display_name:
            plist["CFBundleDisplayName"] = display_name
            plist["CFBundleName"] = display_name
        if bundle_id:
            plist["CFBundleIdentifier"] = bundle_id
        if display_version:
            plist["MeowTokDisplayVersion"] = display_version
        if update_name:
            plist["MeowTokUpdateName"] = update_name

        plist.setdefault("NSPhotoLibraryAddUsageDescription", "MeowTok saves videos and photos to your library.")
        plist.setdefault("NSPhotoLibraryUsageDescription", "MeowTok accesses your photo library for custom icons and saving media.")
        plist["UIFileSharingEnabled"] = False
        plist["LSSupportsOpeningDocumentsInPlace"] = False

        # Ensure meowtok:// URL scheme
        url_types = plist.setdefault("CFBundleURLTypes", [])
        if not any("meowtok" in (t.get("CFBundleURLSchemes") or []) for t in url_types if isinstance(t, dict)):
            url_types.append({"CFBundleURLName": "meowtok", "CFBundleURLSchemes": ["meowtok"]})

        # Remove old code signature directory so signers (SideStore/ESign/AltStore/TrollStore) re-sign cleanly
        code_sig = app_dir / "_CodeSignature"
        if code_sig.exists():
            shutil.rmtree(code_sig)

        plist_path.write_bytes(plistlib.dumps(plist, fmt=plistlib.FMT_BINARY))

        _log(on_log, f"[5/5] Packing {output_ipa}...")
        _pack_ipa(
            str(ipa_stage),
            output_ipa,
            on_progress=(lambda done, tot: on_progress("pack", done, tot)) if on_progress else None,
        )
        out_size = os.path.getsize(output_ipa)
        _log(on_log, f"Done! Output IPA: {output_ipa} ({out_size / (1024 * 1024):.1f} MB)")

        return {
            "output_ipa": os.path.abspath(output_ipa),
            "size_bytes": out_size,
            "bundle_id": plist.get("CFBundleIdentifier"),
            "display_name": plist.get("CFBundleDisplayName"),
            "tiktok_version": info.get("version"),
            "dylib": dylib_name,
            "actions": actions,
        }
    finally:
        shutil.rmtree(work_dir, ignore_errors=True)


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        prog="meowtok-patcher",
        description="MeowTok Patcher by m3owmeres — inject MeowTok into any decrypted TikTok .ipa",
    )
    parser.add_argument("--ipa", help="Path to local decrypted TikTok .ipa")
    parser.add_argument("--ipa-url", help="Direct URL to download decrypted TikTok .ipa")
    parser.add_argument("--mod", help="Path to local meowtok-mod-*.zip or MeowTok.dylib")
    parser.add_argument("--github", default=None, help=f"Download latest mod from GitHub repo (e.g. {DEFAULT_GITHUB_REPO})")
    parser.add_argument("--output", "-o", default="MeowTok.ipa", help="Output patched .ipa path")
    parser.add_argument("--name", default=DEFAULT_DISPLAY_NAME, help="App display name (default: MeowTok)")
    parser.add_argument("--bundle-id", default=None, help="Override CFBundleIdentifier (default: keep TikTok's)")
    parser.add_argument("--version", dest="display_version", default=None, help="Set MeowTokDisplayVersion in Info.plist")
    parser.add_argument("--update-name", default=None, help="Set MeowTokUpdateName in Info.plist")
    parser.add_argument("--icons", default=None, help="Optional folder with alternate app icon PNGs")
    parser.add_argument("--keep-extensions", action="store_true", help="Keep PlugIns/Extensions/Watch (paid cert / TrollStore)")
    parser.add_argument("--inspect", action="store_true", help="Only inspect the input IPA and exit")
    args = parser.parse_args(argv)

    tmp_downloads: List[str] = []
    try:
        ipa_path = args.ipa
        if not ipa_path and args.ipa_url:
            fd, ipa_path = tempfile.mkstemp(suffix=".ipa", prefix="tiktok_")
            os.close(fd)
            tmp_downloads.append(ipa_path)
            download_file(args.ipa_url, ipa_path)

        if not ipa_path:
            parser.error("Provide --ipa <file.ipa> or --ipa-url <https://...>")

        if args.inspect:
            info = inspect_ipa(ipa_path)
            print(json.dumps(info, indent=2, ensure_ascii=False))
            return 0

        mod_path = args.mod
        if not mod_path:
            repo = args.github or DEFAULT_GITHUB_REPO
            print(f"Fetching latest MeowTok release from GitHub ({repo})...")
            releases = fetch_github_releases(repo)
            rel, asset = pick_mod_asset(releases)
            suffix = ".dylib" if asset["name"].lower().endswith(".dylib") else ".zip"
            fd, mod_path = tempfile.mkstemp(suffix=suffix, prefix="meowtok_mod_")
            os.close(fd)
            tmp_downloads.append(mod_path)
            digest = asset.get("digest") or ""
            sha = digest[7:] if digest.startswith("sha256:") else None
            download_file(asset["browser_download_url"], mod_path, expected_sha256=sha)
            if not args.display_version and rel.get("tag_name"):
                args.display_version = rel["tag_name"].lstrip("v")

        # Auto-detect repo's build/icons if --icons wasn't passed
        icons_dir = args.icons
        if not icons_dir:
            repo_icons = Path(__file__).resolve().parent.parent / "build" / "icons"
            if repo_icons.is_dir():
                icons_dir = str(repo_icons)

        patch_ipa(
            ipa_path=ipa_path,
            mod_path=mod_path,
            output_ipa=args.output,
            display_name=args.name,
            bundle_id=args.bundle_id,
            strip_extensions=not args.keep_extensions,
            display_version=args.display_version,
            update_name=args.update_name,
            icons_dir=icons_dir,
        )
        return 0
    finally:
        for p in tmp_downloads:
            try:
                os.remove(p)
            except OSError:
                pass


if __name__ == "__main__":
    sys.exit(main())
