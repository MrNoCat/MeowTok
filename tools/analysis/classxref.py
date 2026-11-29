#!/usr/bin/env python3
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Code that takes the address of an ObjC/Swift class object (ADRP + ADD / LDR within 12
# instructions), found by its runtime name. Usage: classxref.py <macho> <class name> ...
import sys, struct
import numpy as np

path, wanted = sys.argv[1], set(sys.argv[2:])
data = open(path, 'rb').read()
_, _, _, _, ncmds, _, _, _ = struct.unpack_from('<IiiIIIII', data, 0)
segs, sects = [], {}
off = 32
for _ in range(ncmds):
    cmd, size = struct.unpack_from('<II', data, off)
    if cmd == 0x19:
        vmaddr, vmsize, fileoff, filesize, _, _, nsects, _ = struct.unpack_from('<QQQQiiII', data, off + 24)
        segs.append((vmaddr, vmsize, fileoff))
        so = off + 72
        for _ in range(nsects):
            sect = data[so:so + 16].rstrip(b'\0').decode()
            seg = data[so + 16:so + 32].rstrip(b'\0').decode()
            addr, sz, offset = struct.unpack_from('<QQI', data, so + 32)
            sects[(seg, sect)] = (addr, sz, offset)
            so += 80
    off += size

def v2o(va):
    for vm, vs, fo in segs:
        if vm <= va < vm + vs: return va - vm + fo
    return None

def ptr(va):
    o = v2o(va)
    return struct.unpack_from('<Q', data, o)[0] & 0xFFFFFFFFF if o is not None else 0

def cstr(va):
    o = v2o(va)
    if o is None: return None
    return data[o:data.index(b'\0', o)].decode('utf-8', 'replace')

targets = {}
for (seg, sect), (addr, sz, offset) in sects.items():
    if sect != '__objc_classlist': continue
    for i in range(sz // 8):
        cls = struct.unpack_from('<Q', data, offset + i * 8)[0] & 0xFFFFFFFFF
        ro = ptr(cls + 32) & ~7
        name = cstr(ptr(ro + 24)) if ro else None
        if name in wanted: targets[cls] = name
# classrefs pointing at them
for (seg, sect), (addr, sz, offset) in sects.items():
    if sect not in ('__objc_classrefs', '__objc_superrefs'): continue
    for i in range(sz // 8):
        if (struct.unpack_from('<Q', data, offset + i * 8)[0] & 0xFFFFFFFFF) in list(targets):
            targets[addr + i * 8] = targets[struct.unpack_from('<Q', data, offset + i * 8)[0] & 0xFFFFFFFFF] + ' (ref)'
print('targets:', {hex(k): v for k, v in targets.items()}, file=sys.stderr)

taddr, tsz, toff = sects[('__TEXT', '__text')]
ins = np.frombuffer(data, dtype='<u4', count=tsz // 4, offset=toff)
pcs = taddr + np.arange(ins.size, dtype=np.int64) * 4
is_adrp = (ins & 0x9F000000) == 0x90000000
rd = (ins & 0x1F).astype(np.int64)
imm = ((((ins >> 5) & 0x7FFFF).astype(np.int64)) << 2) | ((ins >> 29) & 3).astype(np.int64)
imm = np.where(imm & (1 << 20), imm - (1 << 21), imm) << 12
page = (pcs & ~0xFFF) + imm
is_add = (ins & 0xFFC00000) == 0x91000000
is_ldr = (ins & 0xFFC00000) == 0xF9400000
rn = ((ins >> 5) & 0x1F).astype(np.int64)
imm12 = ((ins >> 10) & 0xFFF).astype(np.int64)
tarr = np.array(sorted(targets), dtype=np.int64)
hits = set()
cand = np.nonzero(is_add | is_ldr)[0]
for k in range(1, 4):
    j = cand[cand >= k]
    a = j - k
    ok = is_adrp[a] & (rd[a] == rn[j])
    addr = page[a] + np.where(is_add[j], imm12[j], imm12[j] * 8)
    m = ok & np.isin(addr, tarr)
    for jj, ad in zip(j[m], addr[m]):
        hits.add((int(pcs[jj]), targets[int(ad)]))
for pc, name in sorted(hits):
    print(hex(pc), name)
