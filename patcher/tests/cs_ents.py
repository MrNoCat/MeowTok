# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
"""Prints the entitlements keys and execseg flags of a thin arm64 Mach-O's code signature (1.2.0 test helper):
   ents=<sorted keys, comma-joined | none> execseg=<hex> der=<none|ok|UNCOVERED|MISMATCH>
der: the DER entitlements blob (slot 7) must be hashed by every CodeDirectory — iOS 15+ rejects it otherwise.
Usage: cs_ents.py <macho>   |   cs_ents.py --app <X.app>  (every Mach-O; prints only problems, exit 1 if any)"""
import hashlib, os
import mmap, plistlib, struct, sys


def check(path):
  f = open(path, "rb")
  m = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)
  magic, = struct.unpack_from("<I", m, 0)
  base = 0
  if magic in (0xCAFEBABE, 0xBEBAFECA):   # fat: take the arm64 slice
      n, = struct.unpack_from(">I", m, 4)
      for i in range(n):
          cpu, _, off, size, _ = struct.unpack_from(">IIIII", m, 8 + 20 * i)
          if cpu == 0x0100000C: base = off
  ncmds, = struct.unpack_from("<I", m, base + 16)
  o, cs = base + 32, None
  for _ in range(ncmds):
      cmd, sz = struct.unpack_from("<II", m, o)
      if cmd == 0x1D: cs = struct.unpack_from("<II", m, o + 8)
      o += sz
  if cs is None: return "nosig"
  sb = base + cs[0]
  _, _, count = struct.unpack_from(">III", m, sb)
  ents, execseg, blobs, cds = None, None, {}, []
  for i in range(count):
      typ, off = struct.unpack_from(">II", m, sb + 12 + 8 * i)
      bm, bl = struct.unpack_from(">II", m, sb + off)
      blobs[typ] = bytes(m[sb + off: sb + off + bl])
      if bm == 0xFADE0C02: cds.append(sb + off)
      if bm == 0xFADE7171: ents = plistlib.loads(bytes(m[sb + off + 8: sb + off + bl]))
      if bm == 0xFADE0C02 and execseg is None:
          ver, = struct.unpack_from(">I", m, sb + off + 8)
          execseg = struct.unpack_from(">Q", m, sb + off + 0x50)[0] if ver >= 0x20400 else 0
  der = "none"
  if 7 in blobs:
      der = "ok"
      for c in cds:
          hoff, = struct.unpack_from(">I", m, c + 16); nsp, = struct.unpack_from(">I", m, c + 24)
          hs, ht = m[c + 36], m[c + 37]
          if nsp < 7: der = "UNCOVERED"; break
          want = (hashlib.sha1 if ht == 1 else hashlib.sha256)(blobs[7]).digest()[:hs]
          if bytes(m[c + hoff - 7 * hs: c + hoff - 6 * hs]) != want: der = "MISMATCH"; break
  return "ents=%s execseg=%#x der=%s" % (",".join(sorted(ents)) if ents else "none", execseg or 0, der)

if sys.argv[1] == "--app":
    bad = 0
    for d, _, files in os.walk(sys.argv[2]):
        for n in files:
            p = os.path.join(d, n)
            with open(p, "rb") as fh: mg = fh.read(4)
            if mg not in (b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe"): continue
            r = check(p)
            if "der=UNCOVERED" in r or "der=MISMATCH" in r or r == "nosig":
                print(os.path.relpath(p, sys.argv[2]), r); bad = 1
    sys.exit(bad)
print(check(sys.argv[1]))
