#!/usr/bin/env python3
"""
End-to-end verification tests for MeowTok Patcher (Mach-O injection + IPA patching + idempotency).
"""

import json
import os
import plistlib
import shutil
import struct
import sys
import tempfile
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from macho_inject import (
    CPU_TYPE_ARM64,
    LC_ENCRYPTION_INFO_64,
    LC_SEGMENT_64,
    MH_MAGIC_64,
    inject_dylib,
    inspect_macho,
)
from meowtok_patcher import inspect_ipa, patch_ipa


def make_mock_macho64(encrypted: bool = False) -> bytes:
    """Create a minimal valid 64-bit arm64 Mach-O with __TEXT segment + 1 section at offset 4096."""
    # segment_command_64 (72 bytes) + 1 section_64 (80 bytes) = 152 bytes
    seg_cmdsize = 72 + 80
    seg = struct.pack(
        "<II16sQQQQIIII",
        LC_SEGMENT_64,
        seg_cmdsize,
        b"__TEXT\x00".ljust(16, b"\x00"),
        0x100000000,
        0x4000,
        0,
        0x4000,
        7,
        5,
        1,  # nsects
        0,
    )
    sec = struct.pack(
        "<16s16sQQIIIIIIII",
        b"__text\x00".ljust(16, b"\x00"),
        b"__TEXT\x00".ljust(16, b"\x00"),
        0x100001000,
        0x100,
        0x1000,  # file offset 4096 -> plenty of header padding
        2,
        0,
        0,
        0,
        0,
        0,
        0,
    )
    cmds = seg + sec
    ncmds = 1
    if encrypted:
        enc = struct.pack("<IIIIII", LC_ENCRYPTION_INFO_64, 24, 0x1000, 0x100, 1, 0)
        cmds += enc
        ncmds += 1

    header = struct.pack(
        "<IIIIIIII",
        MH_MAGIC_64,
        CPU_TYPE_ARM64,
        0,
        2,  # MH_EXECUTE
        ncmds,
        len(cmds),
        0,
        0,
    )
    buf = bytearray(0x2000)
    buf[0 : len(header)] = header
    buf[32 : 32 + len(cmds)] = cmds
    return bytes(buf)


def run_tests() -> None:
    tmp = Path(tempfile.mkdtemp(prefix="meowtok_test_"))
    try:
        # 1. Encrypted Mach-O must be rejected
        enc_bin = make_mock_macho64(encrypted=True)
        assert inspect_macho(enc_bin).is_encrypted is True
        try:
            inject_dylib(enc_bin)
            raise AssertionError("Expected encrypted Mach-O to raise ValueError")
        except ValueError as e:
            assert "FairPlay encrypted" in str(e)

        # 2. Decrypted Mach-O injection + idempotency
        dec_bin = make_mock_macho64(encrypted=False)
        patched, acts = inject_dylib(dec_bin, "@rpath/MeowTok.dylib")
        info = inspect_macho(patched)
        assert "@rpath/MeowTok.dylib" in info.loaded_dylibs
        assert "@executable_path/Frameworks" in info.rpaths
        assert len(acts) == 2

        patched2, acts2 = inject_dylib(patched, "@rpath/MeowTok.dylib")
        assert patched2 == patched
        assert "already present" in acts2[0]

        # 3. Full IPA patch end-to-end
        ipa_in = tmp / "TikTok_47.9.0.ipa"
        plist = {
            "CFBundleIdentifier": "com.zhiliaoapp.musically",
            "CFBundleDisplayName": "TikTok",
            "CFBundleName": "TikTok",
            "CFBundleShortVersionString": "47.9.0",
            "CFBundleVersion": "479001",
            "CFBundleExecutable": "TikTok",
        }
        with zipfile.ZipFile(ipa_in, "w") as zf:
            zf.writestr("Payload/TikTok.app/Info.plist", plistlib.dumps(plist, fmt=plistlib.FMT_BINARY))
            zf.writestr("Payload/TikTok.app/TikTok", dec_bin)
            zf.writestr("Payload/TikTok.app/PlugIns/ShareExt.appex/Info.plist", b"dummy")
            zf.writestr("Payload/TikTok.app/_CodeSignature/CodeResources", b"oldsig")

        mod_zip = tmp / "meowtok-mod-1.0.0.zip"
        with zipfile.ZipFile(mod_zip, "w") as zf:
            zf.writestr("mod.json", json.dumps({"name": "MeowTok", "dylib": "MeowTok.dylib", "version": "1.0.0"}))
            zf.writestr("MeowTok.dylib", dec_bin)

        ipa_out = tmp / "MeowTok_1.0.0.ipa"
        res = patch_ipa(
            ipa_path=str(ipa_in),
            mod_path=str(mod_zip),
            output_ipa=str(ipa_out),
            display_name="MeowTok",
            strip_extensions=True,
            display_version="1.0.0",
            update_name="Meow Edition",
        )
        assert ipa_out.is_file()
        assert res["display_name"] == "MeowTok"
        assert res["bundle_id"] == "com.zhiliaoapp.musically"

        out_info = inspect_ipa(str(ipa_out))
        assert out_info["display_name"] == "MeowTok"
        assert out_info["bundle_id"] == "com.zhiliaoapp.musically"

        with zipfile.ZipFile(ipa_out, "r") as zf:
            names = set(zf.namelist())
            assert "Payload/TikTok.app/Frameworks/MeowTok.dylib" in names
            assert not any("PlugIns/" in n for n in names)
            assert not any("_CodeSignature/" in n for n in names)
            out_plist = plistlib.loads(zf.read("Payload/TikTok.app/Info.plist"))
            assert out_plist["MeowTokDisplayVersion"] == "1.0.0"
            assert out_plist["MeowTokUpdateName"] == "Meow Edition"
            assert any("meowtok" in t.get("CFBundleURLSchemes", []) for t in out_plist["CFBundleURLTypes"])
            out_exe = zf.read("Payload/TikTok.app/TikTok")
            out_macho = inspect_macho(out_exe)
            assert "@rpath/MeowTok.dylib" in out_macho.loaded_dylibs
            assert "@executable_path/Frameworks" in out_macho.rpaths

        # 4. Icon regex must strip both @2x/@3x.png and plain .png
        from meowtok_patcher import _apply_icons
        icons_tmp = tmp / "icons_test"
        app_tmp = tmp / "app_test"
        icons_tmp.mkdir()
        app_tmp.mkdir()
        (icons_tmp / "cld_icon_cat@2x.png").write_bytes(b"\x89PNG\r\n\x1a\n")
        (icons_tmp / "cld_icon_plain.png").write_bytes(b"\x89PNG\r\n\x1a\n")
        pdict = {}
        applied = _apply_icons(app_tmp, pdict, icons_tmp)
        assert "cat" in applied and "plain" in applied
        assert "plain.png" not in applied
        assert pdict["CFBundleIcons"]["CFBundleAlternateIcons"]["plain"]["CFBundleIconFiles"] == ["cld_icon_plain"]

        print("ALL MEOWTOK PATCHER TESTS PASSED!")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    run_tests()
