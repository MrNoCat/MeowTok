#!/usr/bin/env python3
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Callers of objc_msgSend$<selector> stubs (Xcode 14+ selector stubs in __objc_stubs) in a
# thin arm64 Mach-O. Usage: stubxref.py <macho> <selector> [<selector> ...]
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
        vmaddr, vmsize, fileoff, filesize, _, _, nsects, _ = struct.unpack_from('<QQQQiiII', data, off + 24)
        segs.append((vmaddr, vmsize, fileoff, filesize))
        so = off + 72
        for _ in range(nsects):
            sect = data[so:so + 16].rstrip(b'\0').decode()
            seg = data[so + 16:so + 32].rstrip(b'\0').decode()
            addr, sz, offset = struct.unpack_from('<QQI', data, so + 32)
            sects[(seg, sect)] = (addr, sz, offset)
            so += 80
    off += size

def v2o(va):
    for vm, vs, fo, fs in segs:
        if vm <= va < vm + vs:
            return va - vm + fo
    return None

def cstr(va):
    o = v2o(va)
    if o is None: return None
    e = data.index(b'\0', o)
    return data[o:e].decode('utf-8', 'replace')

def words(seg, sect):
    addr, sz, offset = sects[(seg, sect)]
    ins = np.frombuffer(data, dtype='<u4', count=sz // 4, offset=offset)
    return addr, ins

# selref slot → name, for wanted names
selref = {}
for (seg, sect), (addr, sz, offset) in sects.items():
    if sect != '__objc_selrefs': continue
    for i in range(sz // 8):
        raw = struct.unpack_from('<Q', data, offset + i * 8)[0]
        n = cstr(raw & 0xFFFFFFFFF)
        if n in wanted: selref[addr + i * 8] = n

# stubs: adrp x1 + ldr x1,[x1,#off] → stub start
saddr, sins = words('__TEXT', '__objc_stubs')
stub = {}
for i in range(len(sins) - 1):
    a, b = int(sins[i]), int(sins[i + 1])
    if (a & 0x9F00001F) != 0x90000001 or (b & 0xFFC003FF) != 0xF9400021: continue
    pc = saddr + i * 4
    imm = (((a >> 5) & 0x7FFFF) << 2) | ((a >> 29) & 3)
    if imm & (1 << 20): imm -= 1 << 21
    target = (pc & ~0xFFF) + (imm << 12) + ((b >> 10) & 0xFFF) * 8
    if target in selref: stub[pc] = selref[target]
print('stubs:', {n: hex(p) for p, n in stub.items()}, file=sys.stderr)

taddr, tins = words('__TEXT', '__text')
is_bl = ((tins & 0xFC000000) == 0x94000000) | ((tins & 0xFC000000) == 0x14000000)
idx = np.nonzero(is_bl)[0]
imm = (tins[idx] & 0x3FFFFFF).astype(np.int64)
imm = np.where(imm & (1 << 25), imm - (1 << 26), imm) * 4
tgt = taddr + idx.astype(np.int64) * 4 + imm
keys = np.array(sorted(stub), dtype=np.int64)
m = np.isin(tgt, keys)
for j, t in zip(idx[m], tgt[m]):
    print(hex(taddr + int(j) * 4), stub[int(t)])

# Machine-outlined helpers: `ldr x1, [xN, #off]` at the call target, the page in xN set by
# an ADRP just before the call site.
n = len(tins)
inr = (tgt >= taddr) & (tgt < taddr + n * 4)
ti = ((tgt[inr] - taddr) // 4).astype(np.int64)
first = tins[ti]
is_ldr_x1 = (first & 0xFFC0001F) == 0xF9400001
sites = idx[inr][is_ldr_x1]
helpers = first[is_ldr_x1]
targets = set(selref)
found = 0
for j, h in zip(sites, helpers):
    h = int(h)
    rn, off12 = (h >> 5) & 0x1F, ((h >> 10) & 0xFFF) * 8
    for k in range(1, 8):
        a = int(tins[j - k])
        if (a & 0x9F000000) == 0x90000000 and (a & 0x1F) == rn:
            pc = taddr + (int(j) - k) * 4
            imm2 = (((a >> 5) & 0x7FFFF) << 2) | ((a >> 29) & 3)
            if imm2 & (1 << 20): imm2 -= 1 << 21
            sr = (pc & ~0xFFF) + (imm2 << 12) + off12
            if sr in targets:
                print(hex(taddr + int(j) * 4), selref[sr], '(outlined)')
                found += 1
            break
print('outlined hits:', found, file=sys.stderr)
