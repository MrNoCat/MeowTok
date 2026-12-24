#!/usr/bin/env python3
"""
MeowTok Patcher — Pure-Python 64-bit Mach-O LC_LOAD_WEAK_DYLIB & LC_RPATH injector.
Copyright (C) 2026 m3owmeres (@m3owmeres). GNU GPL v3.
"""

import struct
from dataclasses import dataclass
from typing import List, Optional, Tuple, Union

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
MAX_FAT_ARCHS = 64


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


def _read_cstr(buf: Union[bytes, bytearray], offset: int, limit: int) -> str:
    end = buf.find(b"\x00", offset, limit)
    if end == -1:
        end = limit
    return bytes(buf[offset:end]).decode("utf-8", errors="replace")


def _find_arm64_slices(data: Union[bytes, bytearray]) -> Tuple[List[Tuple[int, int]], bool]:
    """Return ([(slice_offset, slice_size), ...], is_fat) for all arm64/arm64e slices of a Mach-O."""
    if len(data) < 32:
        raise ValueError("File too small to be a Mach-O binary")
    magic_le = struct.unpack_from("<I", data, 0)[0]
    magic_be = struct.unpack_from(">I", data, 0)[0]
    if magic_le == MH_MAGIC_64:
        return [(0, len(data))], False
    if magic_be == FAT_MAGIC:
        nfat = struct.unpack_from(">I", data, 4)[0]
        if nfat == 0 or nfat > MAX_FAT_ARCHS or 8 + nfat * 20 > len(data):
            raise ValueError("Invalid FAT Mach-O header")
        header_end = 8 + nfat * 20
        off = 8
        slices: List[Tuple[int, int]] = []
        for _ in range(nfat):
            cputype, _cpusub, foff, fsize, _align = struct.unpack_from(">IIIII", data, off)
            off += 20
            if cputype == CPU_TYPE_ARM64:
                if foff < header_end or fsize < 32 or foff + fsize > len(data):
                    raise ValueError("FAT arm64 slice out of bounds")
                slices.append((foff, fsize))
        if slices:
            # Verify no two FAT slices overlap each other.
            ordered = sorted(slices, key=lambda s: s[0])
            for i in range(len(ordered) - 1):
                if ordered[i][0] + ordered[i][1] > ordered[i + 1][0]:
                    raise ValueError("FAT Mach-O arm64 slices overlap")
            return slices, True
        raise ValueError("Fat Mach-O does not contain an arm64 slice")
    raise ValueError(f"Unsupported Mach-O magic: 0x{magic_le:08X}")


def _find_arm64_slice(data: Union[bytes, bytearray]) -> Tuple[int, int, bool]:
    slices, is_fat = _find_arm64_slices(data)
    return slices[0][0], slices[0][1], is_fat


def inspect_macho(data: bytes) -> MachOInspection:
    try:
        slices, is_fat = _find_arm64_slices(data)
    except ValueError:
        return MachOInspection(False, False, False, [], [], False)

    encrypted = False
    dylibs: List[str] = []
    rpaths: List[str] = []
    has_cs = False

    for idx, (base, size) in enumerate(slices):
        if size < 32 or base + size > len(data):
            return MachOInspection(False, is_fat, False, [], [], False)

        magic, _cpu, _sub, _ft, ncmds, sizeofcmds, _flags, _res = struct.unpack_from("<IIIIIIII", data, base)
        if magic != MH_MAGIC_64:
            return MachOInspection(False, is_fat, False, [], [], False)
        if sizeofcmds > size - 32:
            return MachOInspection(False, is_fat, False, [], [], False)

        pos = base + 32
        end_cmds = pos + sizeofcmds
        for _ in range(ncmds):
            if pos + 8 > end_cmds:
                return MachOInspection(False, is_fat, False, [], [], False)
            cmd, cmdsize = struct.unpack_from("<II", data, pos)
            if cmdsize < 8 or pos + cmdsize > end_cmds:
                return MachOInspection(False, is_fat, False, [], [], False)
            if cmd in (LC_LOAD_DYLIB, LC_LOAD_WEAK_DYLIB):
                if cmdsize < 24:
                    return MachOInspection(False, is_fat, False, [], [], False)
                str_off = struct.unpack_from("<I", data, pos + 8)[0]
                if str_off < 24 or str_off >= cmdsize:
                    return MachOInspection(False, is_fat, False, [], [], False)
                if idx == 0:
                    dylibs.append(_read_cstr(data, pos + str_off, pos + cmdsize))
            elif cmd == LC_RPATH:
                if cmdsize < 12:
                    return MachOInspection(False, is_fat, False, [], [], False)
                str_off = struct.unpack_from("<I", data, pos + 8)[0]
                if str_off < 12 or str_off >= cmdsize:
                    return MachOInspection(False, is_fat, False, [], [], False)
                if idx == 0:
                    rpaths.append(_read_cstr(data, pos + str_off, pos + cmdsize))
            elif cmd in (LC_ENCRYPTION_INFO, LC_ENCRYPTION_INFO_64):
                if cmdsize < 20:
                    return MachOInspection(False, is_fat, False, [], [], False)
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


def _first_section_offset(
    data: Union[bytes, bytearray], base: int, slice_size: int, ncmds: int, sizeofcmds: int
) -> int:
    """Find the lowest non-zero file offset of any section or non-empty segment in the slice."""
    if 32 + sizeofcmds > slice_size:
        raise ValueError("Mach-O load commands exceed slice size")
    pos = base + 32
    end_cmds = pos + sizeofcmds
    lowest = slice_size
    for _ in range(ncmds):
        if pos + 8 > end_cmds:
            break
        cmd, cmdsize = struct.unpack_from("<II", data, pos)
        if cmdsize < 8 or pos + cmdsize > end_cmds:
            break
        if cmd == LC_SEGMENT_64 and cmdsize >= 72:
            seg_fileoff, seg_filesize = struct.unpack_from("<QQ", data, pos + 40)
            if seg_fileoff > 0 and seg_filesize > 0 and seg_fileoff < lowest:
                lowest = seg_fileoff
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

    slices, _is_fat = _find_arm64_slices(data)
    buf = bytearray(data)
    actions: List[str] = []

    for base, slice_size in slices:
        magic, _cpu, _sub, _ft, ncmds, sizeofcmds, _flags, _res = struct.unpack_from("<IIIIIIII", buf, base)
        if magic != MH_MAGIC_64 or sizeofcmds > slice_size - 32:
            raise ValueError("Invalid 64-bit arm64 Mach-O slice")

        slice_rpaths: List[str] = []
        slice_dylibs: List[str] = []
        pos = base + 32
        end_cmds = pos + sizeofcmds
        for _ in range(ncmds):
            if pos + 8 > end_cmds:
                raise ValueError("Truncated Mach-O load commands")
            cmd, cmdsize = struct.unpack_from("<II", buf, pos)
            if cmdsize < 8 or pos + cmdsize > end_cmds:
                raise ValueError("Invalid Mach-O load command size")
            if cmd in (LC_LOAD_DYLIB, LC_LOAD_WEAK_DYLIB) and cmdsize >= 24:
                str_off = struct.unpack_from("<I", buf, pos + 8)[0]
                if 24 <= str_off < cmdsize:
                    name = _read_cstr(buf, pos + str_off, pos + cmdsize)
                    slice_dylibs.append(name)
                    if weak and cmd == LC_LOAD_DYLIB and name == dylib_path:
                        struct.pack_into("<I", buf, pos, LC_LOAD_WEAK_DYLIB)
                        actions.append(f"upgraded LC_LOAD_DYLIB -> LC_LOAD_WEAK_DYLIB {dylib_path}")
            elif cmd == LC_RPATH and cmdsize >= 12:
                str_off = struct.unpack_from("<I", buf, pos + 8)[0]
                if 12 <= str_off < cmdsize:
                    slice_rpaths.append(_read_cstr(buf, pos + str_off, pos + cmdsize))
            pos += cmdsize

        to_append = bytearray()
        added_cmds = 0

        if rpath and rpath not in slice_rpaths:
            to_append += _build_rpath_cmd(rpath)
            added_cmds += 1
            actions.append(f"added LC_RPATH {rpath}")

        if dylib_path not in slice_dylibs:
            to_append += _build_dylib_cmd(dylib_path, weak=weak)
            added_cmds += 1
            actions.append(f"added {'LC_LOAD_WEAK_DYLIB' if weak else 'LC_LOAD_DYLIB'} {dylib_path}")
        else:
            actions.append(f"{dylib_path} already present")

        if added_cmds == 0:
            continue

        cmds_end = 32 + sizeofcmds
        first_sec = _first_section_offset(buf, base, slice_size, ncmds, sizeofcmds)
        available = first_sec - cmds_end
        if len(to_append) > available or cmds_end + len(to_append) > slice_size:
            raise ValueError(
                f"Not enough Mach-O header padding ({available} bytes free, need {len(to_append)} bytes)"
            )

        pad_start = base + cmds_end
        pad_end = pad_start + len(to_append)
        if any(b != 0 for b in buf[pad_start:pad_end]):
            raise ValueError("Mach-O header padding region is not zeroed; refusing to overwrite data")

        new_ncmds = ncmds + added_cmds
        new_sizeofcmds = sizeofcmds + len(to_append)
        if new_ncmds > 0xFFFFFFFF or new_sizeofcmds > 0xFFFFFFFF:
            raise ValueError("Mach-O header ncmds/sizeofcmds overflow")

        buf[pad_start:pad_end] = to_append
        struct.pack_into("<II", buf, base + 16, new_ncmds, new_sizeofcmds)

    return bytes(buf), actions
