# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
"""Independent check of a signed .app (not zsign's own code): for every Mach-O, recompute each
CodeDirectory page hash and special slot (Info.plist, requirements, CodeResources, entitlements),
check the CMS blob signs the first CodeDirectory, and check CodeResources against the files on disk.
Usage: python3 -I verify_signature.py <Payload/X.app> [--cms]"""
import hashlib
import os
import plistlib
import struct
import subprocess
import sys
import tempfile

LC_CODE_SIGNATURE = 0x1D
HASHES = {1: hashlib.sha1, 2: hashlib.sha256}
errors = []


def be32(b, o):
    return struct.unpack_from(">I", b, o)[0]


def slices(data):
    magic = struct.unpack_from("<I", data, 0)[0]
    if magic in (0xFEEDFACF, 0xFEEDFACE):
        yield 0, len(data)
    elif be32(data, 0) == 0xCAFEBABE:
        for i in range(be32(data, 4)):
            off, size = be32(data, 8 + i * 20 + 8), be32(data, 8 + i * 20 + 12)
            yield off, size


def code_signature(data, base):
    ncmds = struct.unpack_from("<I", data, base + 16)[0]
    p = base + 32
    for _ in range(ncmds):
        cmd, size = struct.unpack_from("<II", data, p)
        if cmd == LC_CODE_SIGNATURE:
            off, sz = struct.unpack_from("<II", data, p + 8)
            return base + off, sz
        p += size
    return None


def check_macho(path, app_root, is_main, want_cms):
    data = open(path, "rb").read()
    cdhashes = []
    for base, _ in slices(data):
        cs = code_signature(data, base)
        if not cs:
            errors.append(f"{path}: no LC_CODE_SIGNATURE")
            continue
        off, _ = cs
        sb = data[off:]
        if be32(sb, 0) != 0xFADE0CC0:
            errors.append(f"{path}: bad SuperBlob magic")
            continue
        blobs = {}
        for i in range(be32(sb, 8)):
            t, o = struct.unpack_from(">II", sb, 12 + i * 8)
            blobs.setdefault(t, sb[o:o + be32(sb, o + 4)])
        cds = [blobs[t] for t in (0, 0x1000, 0x1001) if t in blobs]
        if not cds:
            errors.append(f"{path}: no CodeDirectory")
            continue
        for cd in cds:
            (magic, length, version, flags, hash_off, ident_off, n_special, n_code,
             code_limit, hash_size, hash_type, platform, page_log) = struct.unpack_from(">IIIIIIIIIBBBB", cd, 0)
            h = HASHES[hash_type]
            page = 1 << page_log
            for i in range(n_code):
                chunk = data[base + i * page: base + min((i + 1) * page, code_limit)]
                want = cd[hash_off + i * hash_size: hash_off + (i + 1) * hash_size]
                if h(chunk).digest()[:hash_size] != want:
                    errors.append(f"{path}: page {i} hash mismatch ({h().name})")
                    break

            def special(n):
                return cd[hash_off - n * hash_size: hash_off - (n - 1) * hash_size] if n <= n_special else None

            def expect(n, content, what):
                got = special(n)
                if got is None or got == b"\0" * hash_size:
                    return
                if content is None or h(content).digest()[:hash_size] != got:
                    errors.append(f"{path}: special slot {what} mismatch ({h().name})")

            if is_main:
                expect(1, open(os.path.join(app_root, "Info.plist"), "rb").read(), "Info.plist")
                cr = os.path.join(app_root, "_CodeSignature", "CodeResources")
                expect(3, open(cr, "rb").read() if os.path.exists(cr) else None, "CodeResources")
            expect(2, blobs.get(2), "requirements")
            expect(5, blobs.get(5), "entitlements")
            expect(7, blobs.get(7), "DER entitlements")
            cdhashes.append(h(cd).digest()[:20])
        if want_cms:
            cms = blobs.get(0x10000, b"")[8:]
            if len(cms) < 100:
                errors.append(f"{path}: no CMS signature")
            else:
                with tempfile.TemporaryDirectory() as t:
                    open(f"{t}/cms", "wb").write(cms)
                    open(f"{t}/cd", "wb").write(cds[0])
                    r = subprocess.run(["openssl", "cms", "-verify", "-inform", "DER", "-in", f"{t}/cms",
                                        "-content", f"{t}/cd", "-binary", "-noverify", "-out", "/dev/null"],
                                       capture_output=True, text=True)
                    if r.returncode != 0:
                        errors.append(f"{path}: CMS does not verify over the CodeDirectory: {r.stderr.strip()[:200]}")
    return cdhashes


def bundle_exe(bundle):
    info = plistlib.load(open(os.path.join(bundle, "Info.plist"), "rb"))
    return os.path.join(bundle, info["CFBundleExecutable"])


def check_bundle(bundle, want_cms):
    main = bundle_exe(bundle)
    sig = check_macho(main, bundle, True, want_cms)
    cr = plistlib.load(open(os.path.join(bundle, "_CodeSignature", "CodeResources"), "rb"))
    files2 = cr.get("files2", {})
    sealed = set()
    for rel, entry in files2.items():
        full = os.path.join(bundle, rel)
        sealed.add(rel)
        if isinstance(entry, dict) and "cdhash" in entry:
            sub = check_bundle(full, want_cms)
            if entry["cdhash"] not in sub:
                errors.append(f"{rel}: nested cdhash mismatch")
            continue
        h2 = entry.get("hash2") if isinstance(entry, dict) else None
        if h2 is None:
            continue
        if not os.path.exists(full):
            errors.append(f"{rel}: sealed but missing")
        elif hashlib.sha256(open(full, "rb").read()).digest() != h2:
            errors.append(f"{rel}: hash2 mismatch")
    # every file must be sealed (or be the executable / signature itself / inside a sealed bundle)
    nested = [k for k, v in files2.items() if isinstance(v, dict) and "cdhash" in v]
    for dp, _, fns in os.walk(bundle):
        for fn in fns:
            rel = os.path.relpath(os.path.join(dp, fn), bundle)
            if rel.startswith("_CodeSignature/") or os.path.join(bundle, rel) == main or rel in ("Info.plist", "PkgInfo"):  # omitted by Apple rules2
                continue
            if rel in sealed or any(rel.startswith(n + "/") for n in nested):
                continue
            errors.append(f"{os.path.relpath(bundle)}: unsealed file {rel}")
    # loose Mach-O dylibs under Frameworks are signed too
    for dp, _, fns in os.walk(os.path.join(bundle, "Frameworks")):
        for fn in fns:
            if fn.endswith(".dylib"):
                check_macho(os.path.join(dp, fn), bundle, False, want_cms)
    return sig


app = sys.argv[1]
check_bundle(app, "--cms" in sys.argv)
if errors:
    print(f"signature check: {len(errors)} problem(s)")
    for e in errors[:40]:
        print("  " + e)
    sys.exit(1)
print("signature check: ok (all page hashes, special slots, CodeResources, nested cdhashes"
      + (", CMS" if "--cms" in sys.argv else "") + ")")
