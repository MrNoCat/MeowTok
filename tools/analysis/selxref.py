#!/usr/bin/env python3
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Finds every instruction in a thin arm64 Mach-O that loads one of the given selectors
# (ADRP + LDR from __objc_selrefs). Usage: selxref.py <macho> <selector> [<selector> ...]
import sys, struct
import numpy as np

path, wanted = sys.argv[1], set(sys.argv[2:])
data = open(path, 'rb').read()
magic, cpu, sub, ftype, ncmds, sizeofcmds, flags, _ = struct.unpack_from('<IiiIIIII', data, 0)
assert magic == 0xFEEDFACF, hex(magic)
segs, sects = [], {}
off = 32
for _ in range(ncmds):
    cmd, size = struct.unpack_from('<II', data, off)
    if cmd == 0x19:
        segname = data[off + 8:off + 24].rstrip(b'\0').decode()
        vmaddr, vmsize, fileoff, filesize, _, _, nsects, _ = struct.unpack_from('<QQQQiiII', data, off + 24)
        segs.append((vmaddr, vmsize, fileoff, filesize, segname))
        so = off + 72
        for _ in range(nsects):
            sect = data[so:so + 16].rstrip(b'\0').decode()
            seg = data[so + 16:so + 32].rstrip(b'\0').decode()
            addr, sz, offset = struct.unpack_from('<QQI', data, so + 32)
            sects[(seg, sect)] = (addr, sz, offset)
            so += 80
    off += size

def v2o(va):
    for vm, vs, fo, fs, _ in segs:
        if vm <= va < vm + vs:
            return va - vm + fo
    return None

def cstr(va):
    o = v2o(va)
    if o is None: return None
    e = data.index(b'\0', o)
    return data[o:e].decode('utf-8', 'replace')

# selector refs → VA of the ref slot for wanted names
targets = {}
for (seg, sect), (addr, sz, offset) in sects.items():
    if sect != '__objc_selrefs': continue
    for i in range(sz // 8):
        raw = struct.unpack_from('<Q', data, offset + i * 8)[0]
        name = cstr(raw & 0xFFFFFFFFF)
        if name in wanted:
            targets[addr + i * 8] = name
print('selrefs found:', {n: hex(a) for a, n in targets.items()}, file=sys.stderr)
if not targets: sys.exit(1)

taddr, tsize, toff = sects[('__TEXT', '__text')]
ins = np.frombuffer(data, dtype='<u4', count=tsize // 4, offset=toff)
pcs = taddr + np.arange(ins.size, dtype=np.int64) * 4
is_adrp = (ins & 0x9F000000) == 0x90000000
rd = (ins & 0x1F).astype(np.int64)
immlo = ((ins >> 29) & 3).astype(np.int64)
immhi = ((ins >> 5) & 0x7FFFF).astype(np.int64)
imm = (immhi << 2) | immlo
imm = np.where(imm & (1 << 20), imm - (1 << 21), imm) << 12
page = (pcs & ~0xFFF) + imm
is_ldr = (ins & 0xFFC00000) == 0xF9400000
rn = ((ins >> 5) & 0x1F).astype(np.int64)
off12 = ((ins >> 10) & 0xFFF).astype(np.int64) * 8
tarr = np.array(sorted(targets), dtype=np.int64)
hits = set()
ldr_idx = np.nonzero(is_ldr)[0]
for k in range(1, 13):
    j = ldr_idx[ldr_idx >= k]
    a = j - k
    ok = is_adrp[a] & (rd[a] == rn[j])
    addr = page[a] + off12[j]
    m = ok & np.isin(addr, tarr)
    for jj, ad in zip(j[m], addr[m]):
        hits.add((int(pcs[jj]), targets[int(ad)]))
for pc, name in sorted(hits):
    print(hex(pc), name)
