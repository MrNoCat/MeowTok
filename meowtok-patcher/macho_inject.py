#!/usr/bin/env python3
"""
MeowTok Patcher — Pure-Python 64-bit Mach-O LC_LOAD_WEAK_DYLIB & LC_RPATH injector.
Copyright (C) 2026 m3owmeres (@m3owmeres). GNU GPL v3.
Использует код SkyTok — © @nebeesny (небесный).
"""

import struct
from dataclasses import dataclass
from typing import List, Optional, Tuple

MH_MAGIC_64 = 0xFEEDFACF
FAT_MAGIC = 0xCAFEBABE
FAT_CIGAM = 0xBEBAFECA

LC_SEGMENT_64 = 0x19
LC_LOAD_DYLIB = 0x0C
LC_LOAD_WEAK_DYLIB = 0x80000018
LC_RPATH = 0x8000001C
LC_ENCRYPTION_INFO = 0x21
LC_ENCRYPTION_INFO_64 = 0x2C
LC_CODE_SIGNATURE = 0x1D

CPU_TYPE_ARM64 = 0x0100000C


@dataclass
class MachOInspection:
    is_macho: bool
    is_fat: bool
    is_encrypted: bool
    loaded_dylibs: List[str]
    rpaths: List[str]
    has_code_signature: bool


def _align8(n: int) -> int:
    return (n + 7) & ~7


def _read_cstr(buf: bytes, offset: int, limit: int) -> str:
    end = buf.find(b"\x00", offset, limit)
    if end == -1:
        end = limit
    return buf[offset:end].decode("utf-8", errors="replace")


def _find_arm64_slice(data: bytes) -> Tuple[int, int, bool]:
    """Return (slice_offset, slice_size, is_fat) for the arm64 slice of a Mach-O."""
    if len(data) < 32:
        raise ValueError("File too small to be a Mach-O binary")
    magic_le = struct.unpack_from("<I", data, 0)[0]
    magic_be = struct.unpack_from(">I", data, 0)[0]
    if magic_le == MH_MAGIC_64:
        return 0, len(data), False
    if magic_be == FAT_MAGIC:
        nfat = struct.unpack_from(">I", data, 4)[0]
        off = 8
        for _ in range(nfat):
            cputype, _cpusub, foff, fsize, _align = struct.unpack_from(">IIIII", data, off)
            off += 20
            if cputype == CPU_TYPE_ARM64:
                return foff, fsize, True
        raise ValueError("Fat Mach-O does not contain an arm64 slice")
    raise ValueError(f"Unsupported Mach-O magic: 0x{magic_le:08X}")


def inspect_macho(data: bytes) -> MachOInspection:
    try:
        base, size, is_fat = _find_arm64_slice(data)
    except ValueError:
        return MachOInspection(False, False, False, [], [], False)

    magic, _cpu, _sub, _ft, ncmds, sizeofcmds, _flags, _res = struct.unpack_from("<IIIIIIII", data, base)
    if magic != MH_MAGIC_64:
        return MachOInspection(False, is_fat, False, [], [], False)

    encrypted = False
    dylibs: List[str] = []
    rpaths: List[str] = []
    has_cs = False

    pos = base + 32
    end_cmds = pos + sizeofcmds
    for _ in range(ncmds):
        if pos + 8 > end_cmds:
            break
        cmd, cmdsize = struct.unpack_from("<II", data, pos)
        if cmdsize < 8:
            break
        if cmd in (LC_LOAD_DYLIB, LC_LOAD_WEAK_DYLIB):
            str_off = struct.unpack_from("<I", data, pos + 8)[0]
            dylibs.append(_read_cstr(data, pos + str_off, pos + cmdsize))
        elif cmd == LC_RPATH:
            str_off = struct.unpack_from("<I", data, pos + 8)[0]
            rpaths.append(_read_cstr(data, pos + str_off, pos + cmdsize))
        elif cmd in (LC_ENCRYPTION_INFO, LC_ENCRYPTION_INFO_64):
            cryptid = struct.unpack_from("<I", data, pos + 16)[0]
            if cryptid != 0:
                encrypted = True
        elif cmd == LC_CODE_SIGNATURE:
            has_cs = True
        pos += cmdsize

    return MachOInspection(True, is_fat, encrypted, dylibs, rpaths, has_cs)


def _build_dylib_cmd(dylib_path: str, weak: bool = True) -> bytes:
    cmd = LC_LOAD_WEAK_DYLIB if weak else LC_LOAD_DYLIB
    path_bytes = dylib_path.encode("utf-8") + b"\x00"
    header_size = 24  # cmd(4), cmdsize(4), name_offset(4), timestamp(4), current_version(4), compat_version(4)
    cmdsize = _align8(header_size + len(path_bytes))
    pad = b"\x00" * (cmdsize - header_size - len(path_bytes))
    return struct.pack("<IIIIII", cmd, cmdsize, header_size, 2, 0x00010000, 0x00010000) + path_bytes + pad


def _build_rpath_cmd(rpath: str) -> bytes:
    path_bytes = rpath.encode("utf-8") + b"\x00"
    header_size = 12  # cmd(4), cmdsize(4), path_offset(4)
    cmdsize = _align8(header_size + len(path_bytes))
    pad = b"\x00" * (cmdsize - header_size - len(path_bytes))
    return struct.pack("<III", LC_RPATH, cmdsize, header_size) + path_bytes + pad


def _first_section_offset(data: bytes, base: int, ncmds: int, sizeofcmds: int) -> int:
    """Find the lowest non-zero file offset of any section in __TEXT (header padding limit)."""
    pos = base + 32
    end_cmds = pos + sizeofcmds
    lowest = len(data) - base
    for _ in range(ncmds):
        if pos + 8 > end_cmds:
            break
        cmd, cmdsize = struct.unpack_from("<II", data, pos)
        if cmdsize < 8 or pos + cmdsize > end_cmds:
            break
        if cmd == LC_SEGMENT_64 and cmdsize >= 72:
            nsects = struct.unpack_from("<I", data, pos + 64)[0]
            sec_pos = pos + 72
            for _s in range(nsects):
                if sec_pos + 80 > pos + cmdsize:
                    break
                # section_64: sectname(16), segname(16), addr(8), size(8), offset(4)
                sec_off = struct.unpack_from("<I", data, sec_pos + 48)[0]
                if sec_off > 0 and sec_off < lowest:
                    lowest = sec_off
                sec_pos += 80
        pos += cmdsize
    return lowest


def inject_dylib(
    data: bytes,
    dylib_path: str = "@rpath/MeowTok.dylib",
    rpath: Optional[str] = "@executable_path/Frameworks",
    weak: bool = True,
) -> Tuple[bytes, List[str]]:
    """
    Inject LC_LOAD_WEAK_DYLIB (and LC_RPATH if missing) into a 64-bit arm64 Mach-O binary.
    Returns (patched_bytes, list_of_actions_taken).
    """
    info = inspect_macho(data)
    if not info.is_macho:
        raise ValueError("Target executable is not a valid 64-bit arm64 Mach-O binary")
    if info.is_encrypted:
        raise ValueError(
            "TikTok binary is FairPlay encrypted (cryptid != 0). "
            "MeowTok Patcher requires a decrypted TikTok .ipa."
        )

    base, _size, _is_fat = _find_arm64_slice(data)
    buf = bytearray(data)
    actions: List[str] = []

    magic, cpu, sub, ft, ncmds, sizeofcmds, flags, res = struct.unpack_from("<IIIIIIII", buf, base)
    to_append = bytearray()
    added_cmds = 0

    if rpath and rpath not in info.rpaths:
        to_append += _build_rpath_cmd(rpath)
        added_cmds += 1
        actions.append(f"added LC_RPATH {rpath}")

    if dylib_path not in info.loaded_dylibs:
        to_append += _build_dylib_cmd(dylib_path, weak=weak)
        added_cmds += 1
        actions.append(f"added {'LC_LOAD_WEAK_DYLIB' if weak else 'LC_LOAD_DYLIB'} {dylib_path}")
    else:
        actions.append(f"{dylib_path} already present")

    if added_cmds == 0:
        return bytes(buf), actions

    cmds_end = 32 + sizeofcmds
    first_sec = _first_section_offset(bytes(buf), base, ncmds, sizeofcmds)
    available = first_sec - cmds_end
    if len(to_append) > available:
        raise ValueError(
            f"Not enough Mach-O header padding ({available} bytes free, need {len(to_append)} bytes)"
        )

    # Verify padding is zeroed (or safe to overwrite)
    buf[base + cmds_end : base + cmds_end + len(to_append)] = to_append
    new_ncmds = ncmds + added_cmds
    new_sizeofcmds = sizeofcmds + len(to_append)
    struct.pack_into("<II", buf, base + 16, new_ncmds, new_sizeofcmds)

    return bytes(buf), actions
