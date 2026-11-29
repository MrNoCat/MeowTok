#!/usr/bin/env python3
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# Keeps the newest KEEP releases in the public and the beta feed; files no kept release points to are listed
# (dry run) or removed (--apply). Runs ON the server: python3 prune.py [--apply] [KEEP]
import json, os, re, sys
# Only release packages are ever removed; anything else in files/ (the mod's emoji fonts…) stays.
RELEASE_FILE = re.compile(r"^(skytok-mod-[0-9.]+\.zip|SkytokPatcher-[0-9.]+\.ipa|TikTok-[0-9.]+\.ipa)$")
D = "/var/lib/skytok"
apply = "--apply" in sys.argv
nums = [a for a in sys.argv[1:] if a.isdigit()]
KEEP = int(nums[0]) if nums else 10
def load(p):
    try: return json.load(open(p, encoding="utf-8"))
    except FileNotFoundError: return []
pub_p, beta_p = f"{D}/releases/releases.json", f"{D}/releases/beta/releases.json"
pub, beta = load(pub_p), load(beta_p)
key = lambda r: r.get("published_at") or ""
pub.sort(key=key, reverse=True); beta.sort(key=key, reverse=True)
kpub, kbeta = pub[:KEEP], beta[:KEEP]
used = set()
for r in kpub + kbeta:
    for a in r.get("assets", []):
        u = a.get("browser_download_url", "")
        i = u.find("/", 8)
        if i > 0: used.add(u[i + 1:])
gone = []
for sub, base in (("files", f"{D}/releases/files"), ("beta/files", f"{D}/releases/beta/files")):
    if not os.path.isdir(base): continue
    for n in sorted(os.listdir(base)):
        if RELEASE_FILE.match(n) and f"{sub}/{n}" not in used: gone.append(f"releases/{sub}/{n}")
tdir = f"{D}/tiktok"
for n in sorted(os.listdir(tdir)) if os.path.isdir(tdir) else []:
    if RELEASE_FILE.match(n) and f"tiktok/{n}" not in used: gone.append(f"tiktok/{n}")
size = sum(os.path.getsize(f"{D}/{g}") for g in gone)
print(f"public {len(pub)}->{len(kpub)} (oldest kept {kpub[-1]['tag_name'] if kpub else '-'}), beta {len(beta)}->{len(kbeta)}")
print(f"files to remove: {len(gone)}, {size/1048576:.1f} MB")
for g in gone: print("  " + g)
if apply:
    for p, data in ((pub_p, kpub), (beta_p, kbeta)):
        if os.path.exists(p):
            tmp = p + ".up"; json.dump(data, open(tmp, "w", encoding="utf-8"), ensure_ascii=False, indent=1); os.replace(tmp, p)
    for g in gone: os.remove(f"{D}/{g}")
    print("applied")
