#!/usr/bin/env python3
"""
Security & fuzzing verification suite for MeowTok Python Patcher.
Tests Zip Slip, Zip Bomb, corrupted archives, Mach-O bounds/fuzzing,
SSRF/CGNAT URL validation, and Web Patcher HTTP hardening.
Uses Python 3 standard library only.
"""

import http.client
import io
import json
import os
import plistlib
import random
import shutil
import struct
import sys
import tempfile
import threading
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import macho_inject
import meowtok_patcher
import web_patcher
from test_patcher import make_mock_macho64


def _assert_raises(exc_type, fn, *args, **kwargs):
    try:
        fn(*args, **kwargs)
    except exc_type as e:
        return e
    except Exception as e:
        raise AssertionError(f"Expected {exc_type.__name__}, got {type(e).__name__}: {e}") from e
    raise AssertionError(f"Expected {exc_type.__name__}, but no exception was raised")


def test_zip_slip(tmp: Path) -> None:
    bad_names = [
        "../evil.txt",
        "Payload/../../evil.txt",
        "/etc/passwd",
        "Payload\\..\\evil.txt",
        "C:evil.txt",
        "Payload/sub/./ok.txt",
        "",
        "/",
    ]
    for i, bad in enumerate(bad_names):
        zpath = tmp / f"slip_{i}.zip"
        out_dir = tmp / f"slip_out_{i}"
        out_dir.mkdir()
        with zipfile.ZipFile(zpath, "w") as zf:
            zi = zipfile.ZipInfo(bad)
            zf.writestr(zi, b"pwned")
        _assert_raises(ValueError, meowtok_patcher._extract_zip_preserve_perms, str(zpath), str(out_dir))
        assert not (tmp / "evil.txt").exists(), f"Zip Slip wrote outside root for {bad!r}"

    # Symlink entry inside archive must be refused
    sym_zip = tmp / "symlink.zip"
    sym_out = tmp / "symlink_out"
    sym_out.mkdir()
    with zipfile.ZipFile(sym_zip, "w") as zf:
        zi = zipfile.ZipInfo("Payload/TikTok.app/link")
        zi.create_system = 3
        zi.external_attr = (0o120777 << 16)
        zf.writestr(zi, b"/etc/passwd")
    _assert_raises(ValueError, meowtok_patcher._extract_zip_preserve_perms, str(sym_zip), str(sym_out))


def test_zip_bomb_and_corrupt(tmp: Path) -> None:
    # 1. Oversized Info.plist (> MAX_PLIST_BYTES) must be rejected without reading unbounded memory
    bomb_ipa = tmp / "plist_bomb.ipa"
    with zipfile.ZipFile(bomb_ipa, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        zf.writestr("Payload/TikTok.app/Info.plist", b"A" * (meowtok_patcher.MAX_PLIST_BYTES + 65536))
    _assert_raises(ValueError, meowtok_patcher.inspect_ipa, str(bomb_ipa))

    # 2. High compression ratio (>100:1 on >16 MiB entry) must be rejected
    ratio_zip = tmp / "ratio_bomb.zip"
    ratio_out = tmp / "ratio_out"
    ratio_out.mkdir()
    with zipfile.ZipFile(ratio_zip, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        zf.writestr("Payload/TikTok.app/zeros.bin", b"\x00" * (20 * 1024 * 1024))
    _assert_raises(ValueError, meowtok_patcher._extract_zip_preserve_perms, str(ratio_zip), str(ratio_out))

    # 3. Entry count limit (temporarily tighten limit to test boundary fast)
    orig_max_files = meowtok_patcher.MAX_ZIP_FILES
    try:
        meowtok_patcher.MAX_ZIP_FILES = 10
        many_zip = tmp / "many.zip"
        many_out = tmp / "many_out"
        many_out.mkdir()
        with zipfile.ZipFile(many_zip, "w") as zf:
            for idx in range(12):
                zf.writestr(f"Payload/f{idx}.txt", b"x")
        _assert_raises(ValueError, meowtok_patcher._extract_zip_preserve_perms, str(many_zip), str(many_out))
    finally:
        meowtok_patcher.MAX_ZIP_FILES = orig_max_files

    # 4. Corrupted / truncated ZIP must fail cleanly
    corrupt_zip = tmp / "corrupt.ipa"
    corrupt_zip.write_bytes(b"PK\x03\x04\x14\x00truncated_garbage_data")
    _assert_raises(zipfile.BadZipFile, meowtok_patcher.inspect_ipa, str(corrupt_zip))
    _assert_raises(zipfile.BadZipFile, meowtok_patcher._extract_zip_preserve_perms, str(corrupt_zip), str(tmp / "corrupt_out"))

    # 5. Malicious CFBundleExecutable path traversal inside Info.plist
    bad_exe_ipa = tmp / "bad_exe.ipa"
    bad_mod = tmp / "dummy_mod.zip"
    dec_bin = make_mock_macho64(encrypted=False)
    with zipfile.ZipFile(bad_mod, "w") as zf:
        zf.writestr("mod.json", json.dumps({"name": "MeowTok", "dylib": "MeowTok.dylib", "version": "1.0.0"}))
        zf.writestr("MeowTok.dylib", dec_bin)
    plist = {
        "CFBundleIdentifier": "com.zhiliaoapp.musically",
        "CFBundleExecutable": "../../evil",
    }
    with zipfile.ZipFile(bad_exe_ipa, "w") as zf:
        zf.writestr("Payload/TikTok.app/Info.plist", plistlib.dumps(plist, fmt=plistlib.FMT_BINARY))
        zf.writestr("Payload/TikTok.app/TikTok", dec_bin)
    _assert_raises(
        ValueError,
        meowtok_patcher.patch_ipa,
        str(bad_exe_ipa),
        str(bad_mod),
        str(tmp / "out_bad_exe.ipa"),
    )


def _make_fat_macho(slices):
    """Build a FAT Mach-O from [(cputype, payload_bytes), ...]."""
    nfat = len(slices)
    header_size = 8 + nfat * 20
    offset = ((header_size + 0xFFF) // 0x1000) * 0x1000
    fat_entries = bytearray()
    body = bytearray(offset)
    body[0:8] = struct.pack(">II", macho_inject.FAT_MAGIC, nfat)
    for cputype, payload in slices:
        fat_entries += struct.pack(">IIIII", cputype, 0, offset, len(payload), 12)
        body += payload
        offset += len(payload)
    body[8:8 + len(fat_entries)] = fat_entries
    return bytes(body)


def test_macho_bounds_and_fuzz() -> None:
    valid_thin = make_mock_macho64(encrypted=False)

    # 1. Invalid FAT headers
    for nfat in (0, 65, 0xFFFFFFFF):
        bad_fat = struct.pack(">II", macho_inject.FAT_MAGIC, nfat) + b"\x00" * 64
        assert not macho_inject.inspect_macho(bad_fat).is_macho
        _assert_raises(ValueError, macho_inject.inject_dylib, bad_fat)

    # 2. FAT arm64 slice overlapping FAT header or out of bounds
    bad_fat_overlap = struct.pack(">II", macho_inject.FAT_MAGIC, 1) + struct.pack(
        ">IIIII", macho_inject.CPU_TYPE_ARM64, 0, 8, 64, 12
    ) + b"\x00" * 128
    assert not macho_inject.inspect_macho(bad_fat_overlap).is_macho
    _assert_raises(ValueError, macho_inject.inject_dylib, bad_fat_overlap)

    bad_fat_oob = struct.pack(">II", macho_inject.FAT_MAGIC, 1) + struct.pack(
        ">IIIII", macho_inject.CPU_TYPE_ARM64, 0, 4096, 8192, 12
    ) + b"\x00" * 128
    assert not macho_inject.inspect_macho(bad_fat_oob).is_macho
    _assert_raises(ValueError, macho_inject.inject_dylib, bad_fat_oob)

    # 3. cmdsize == 0 must NOT infinite-loop; sizeofcmds overflow must fail closed
    malformed = bytearray(valid_thin)
    struct.pack_into("<I", malformed, 32 + 4, 0)  # first load command cmdsize = 0
    assert not macho_inject.inspect_macho(bytes(malformed)).is_macho
    _assert_raises(ValueError, macho_inject.inject_dylib, bytes(malformed))

    overflow_cmds = bytearray(valid_thin)
    struct.pack_into("<I", overflow_cmds, 20, 0x7FFFFFFF)  # sizeofcmds
    assert not macho_inject.inspect_macho(bytes(overflow_cmds)).is_macho
    _assert_raises(ValueError, macho_inject.inject_dylib, bytes(overflow_cmds))

    # 4. Non-zero header padding before first section must be refused (no silent code overwrite)
    dirty_pad = bytearray(valid_thin)
    dirty_pad[32 + 152] = 0xCC  # non-zero byte right after load commands
    _assert_raises(ValueError, macho_inject.inject_dylib, bytes(dirty_pad))

    # 5. Multi-slice FAT injection must preserve other slices untouched
    other_slice = b"OTHER_SLICE_MAGIC_" + (b"\x5A" * 4078)
    fat_bin = _make_fat_macho([(0x01000007, other_slice), (macho_inject.CPU_TYPE_ARM64, valid_thin)])
    patched_fat, _acts = macho_inject.inject_dylib(fat_bin, "@rpath/MeowTok.dylib")
    assert other_slice in patched_fat, "Non-arm64 FAT slice was corrupted"
    assert "@rpath/MeowTok.dylib" in macho_inject.inspect_macho(patched_fat).loaded_dylibs

    # 5b. Overlapping FAT arm64 slices must be rejected
    overlap_fat = bytearray(
        struct.pack(">II", macho_inject.FAT_MAGIC, 2)
        + struct.pack(">IIIII", macho_inject.CPU_TYPE_ARM64, 0, 0x1000, len(valid_thin), 12)
        + struct.pack(">IIIII", macho_inject.CPU_TYPE_ARM64, 2, 0x1800, len(valid_thin), 12)
    )
    overlap_fat.extend(b"\x00" * (0x1000 - len(overlap_fat)))
    overlap_fat.extend(valid_thin)
    overlap_fat.extend(b"\x00" * 0x1000)
    assert not macho_inject.inspect_macho(bytes(overlap_fat)).is_macho
    _assert_raises(ValueError, macho_inject.inject_dylib, bytes(overlap_fat))

    # 5c. Second FAT arm64 slice encrypted -> inspect_macho reports encrypted and inject_dylib refuses
    enc_thin = make_mock_macho64(encrypted=True)
    mixed_fat = _make_fat_macho([
        (macho_inject.CPU_TYPE_ARM64, valid_thin),
        (macho_inject.CPU_TYPE_ARM64, enc_thin),
    ])
    assert macho_inject.inspect_macho(mixed_fat).is_encrypted is True
    _assert_raises(ValueError, macho_inject.inject_dylib, mixed_fat)

    # 6. Deterministic fuzzing (500 mutated & random Mach-O cases)
    rng = random.Random(20261217)
    seeds = [valid_thin, fat_bin]
    for i in range(500):
        if i % 3 == 0:
            # Pure random bytes (0..512 bytes)
            sample = rng.randbytes(rng.randint(0, 512))
        else:
            buf = bytearray(seeds[i % 2])
            if i % 5 == 0:
                buf = buf[:rng.randint(0, len(buf))]
            for _ in range(rng.randint(1, 16)):
                if not buf:
                    break
                pos = rng.randint(0, len(buf) - 1)
                buf[pos] = rng.randint(0, 255)
            sample = bytes(buf)

        # inspect_macho must never raise
        info = macho_inject.inspect_macho(sample)
        assert isinstance(info.is_macho, bool)
        # inject_dylib must only succeed or raise ValueError
        try:
            macho_inject.inject_dylib(sample, "@rpath/MeowTok.dylib")
        except ValueError:
            pass


def test_ssrf_and_repo_validation() -> None:
    bad_urls = [
        "http://example.com/file.ipa",
        "file:///etc/passwd",
        "ftp://example.com/file.ipa",
        "https://user:pass@example.com/file.ipa",
        "https://localhost/file.ipa",
        "https://sub.localhost/file.ipa",
        "https://printer.local/file.ipa",
        "https://metadata.internal/file.ipa",
        "https://127.0.0.1/file.ipa",
        "https://10.0.0.1/file.ipa",
        "https://172.16.0.1/file.ipa",
        "https://192.168.1.1/file.ipa",
        "https://169.254.169.254/latest/meta-data/",
        "https://100.64.0.1/file.ipa",            # RFC 6598 CGNAT
        "https://100.127.255.254/file.ipa",       # RFC 6598 CGNAT upper bound
        "https://[::1]/file.ipa",
        "https://[::ffff:127.0.0.1]/file.ipa",
        "https://[::ffff:100.64.0.1]/file.ipa",
    ]
    for url in bad_urls:
        _assert_raises((ValueError, RuntimeError), meowtok_patcher._validate_https_url_with_ip, url)

    bad_repos = [
        "",
        "../evil",
        "owner/repo/extra",
        "owner/..",
        "owner/repo?foo=bar",
        "owner/repo#frag",
        "owner/repo with spaces",
    ]
    for repo in bad_repos:
        _assert_raises(ValueError, meowtok_patcher._validate_github_repo, repo)
    assert meowtok_patcher._validate_github_repo("MrNoCat/MeowTok") == "MrNoCat/MeowTok"


def test_web_patcher_security(tmp: Path) -> None:
    # 1. _safe_filename sanitization
    assert web_patcher._safe_filename("../../etc/passwd", "fb.ipa") == "passwd"
    assert web_patcher._safe_filename("...hidden", "fb.ipa") == "hidden"
    assert web_patcher._safe_filename("...", "fb.ipa") == "fb.ipa"
    assert web_patcher._safe_filename("bad\r\nname.ipa", "fb.ipa") == "bad__name.ipa"

    # 2. _stream_multipart_to_dir rejects CRLF injection and non-multipart Content-Type
    _assert_raises(
        ValueError,
        web_patcher._stream_multipart_to_dir,
        io.BytesIO(b""),
        "multipart/form-data; boundary=abc\r\nX-Injected: 1",
        0,
        tmp,
    )
    _assert_raises(
        ValueError,
        web_patcher._stream_multipart_to_dir,
        io.BytesIO(b""),
        "application/json",
        0,
        tmp,
    )

    # 3. Live loopback HTTP hardening checks (Host allowlist, CSRF, headers, download path)
    srv = web_patcher.ThreadedTCPServer(("127.0.0.1", 0), web_patcher.PatcherHandler)
    port = srv.server_address[1]
    t = threading.Thread(target=srv.serve_forever, daemon=True)
    t.start()
    try:
        # Valid GET /
        conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
        conn.request("GET", "/", headers={"Host": f"127.0.0.1:{port}"})
        resp = conn.getresponse()
        body = resp.read()
        assert resp.status == 200, f"Expected 200, got {resp.status}"
        assert resp.getheader("X-Content-Type-Options") == "nosniff"
        assert resp.getheader("X-Frame-Options") == "DENY"
        assert resp.getheader("Cache-Control") == "no-store"
        assert "default-src 'self'" in (resp.getheader("Content-Security-Policy") or "")
        assert b"MeowTok Patcher" in body
        conn.close()

        # DNS rebinding attempt (evil Host header) -> 403
        conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
        conn.request("GET", "/", headers={"Host": "attacker.evil.com"})
        resp = conn.getresponse()
        resp.read()
        assert resp.status == 403, f"Expected 403 on evil Host, got {resp.status}"
        conn.close()

        # POST /api/patch without CSRF token -> 403
        conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
        conn.request(
            "POST",
            "/api/patch",
            body=b"",
            headers={
                "Host": f"127.0.0.1:{port}",
                "Content-Type": "multipart/form-data; boundary=test",
                "Content-Length": "0",
            },
        )
        resp = conn.getresponse()
        resp.read()
        assert resp.status == 403, f"Expected 403 without CSRF, got {resp.status}"
        conn.close()

        # POST /api/patch with CSRF token but non-multipart Content-Type -> 400
        conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
        conn.request(
            "POST",
            "/api/patch",
            body=b"{}",
            headers={
                "Host": f"127.0.0.1:{port}",
                "X-Patcher-Token": web_patcher.CSRF_TOKEN,
                "Content-Type": "application/json",
                "Content-Length": "2",
            },
        )
        resp = conn.getresponse()
        resp.read()
        assert resp.status == 400, f"Expected 400 on bad Content-Type, got {resp.status}"
        conn.close()

        # Path traversal on /api/download -> 404
        conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
        conn.request("GET", "/api/download/../../etc/passwd", headers={"Host": f"127.0.0.1:{port}"})
        resp = conn.getresponse()
        resp.read()
        assert resp.status == 404, f"Expected 404 on invalid download id, got {resp.status}"
        conn.close()
    finally:
        srv.shutdown()
        srv.server_close()

    # 4. Port-80 Host header allowlist check (no explicit :80)
    class _FakeSrv:
        server_address = ("127.0.0.1", 80)

    fake_h = object.__new__(web_patcher.PatcherHandler)
    fake_h.server = _FakeSrv()
    allowed80 = fake_h._allowed_hosts()
    assert "localhost" in allowed80 and "127.0.0.1" in allowed80 and "127.0.0.1:80" in allowed80


def run_all() -> None:
    tmp = Path(tempfile.mkdtemp(prefix="meowtok_sec_test_"))
    try:
        test_zip_slip(tmp)
        print("[PASS] Zip Slip & symlink rejection")
        test_zip_bomb_and_corrupt(tmp)
        print("[PASS] Zip Bomb, entry limit, corrupt ZIP & bad CFBundleExecutable")
        test_macho_bounds_and_fuzz()
        print("[PASS] Mach-O bounds validation & 500-case fuzzing")
        test_ssrf_and_repo_validation()
        print("[PASS] SSRF/CGNAT URL & GitHub repo validation")
        test_web_patcher_security(tmp)
        print("[PASS] Web Patcher Host/CSRF/CRLF/headers hardening")
        print("ALL MEOWTOK SECURITY TESTS PASSED!")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    run_all()
