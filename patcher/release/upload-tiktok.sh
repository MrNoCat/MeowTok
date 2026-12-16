#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Puts a TikTok IPA on the MeowTok releases server so Meow Patcher downloads it by itself.
# ONLY run this when the owner has said so for this exact file (it publishes a ~0.5 GB third-party app).
#   bash patcher/release/upload-tiktok.sh "/path/to/_ TikTok_v47.5.0-AppAssassin.ipa"
# KV values are limited to 25 MiB, so the file goes up as 24 MiB chunks (tiktok/<name>/<i>) + tiktok/<name>/meta;
# worker.js streams them back as one file. Then every release in releases.json whose notes say
# "tiktok: <that version>" gets a TikTok-<ver>.ipa asset (url, size, sha256 digest), and the feed goes up last.
# Run from ~/Claudetok on Linux (needs node/npx + a live wrangler login).
set -u
IPA="${1:?usage: upload-tiktok.sh <tiktok.ipa>}"
BASE="${MEOWTOK_RELEASES_BASE:-https://api.github.com/repos/m3owmeres/MeowTok}"   # 0.91: own server (server/vps)
SRV="${MEOWTOK_SERVER:-root@YOUR_SERVER_IP}"
SSHK=(-i "$HOME/.ssh/meowtok_server" -o BatchMode=yes -o ConnectTimeout=20)
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
WORKER="$ROOT/server/releases-worker"
OUT="$HERE/out"
CH="$OUT/tiktok-chunks"
WSLROOT="$ROOT"   # was /mnt/d/Claudetok (WSL); now native Linux
WSL() { "$@"; }   # was: wsl -d Ubuntu-24.04 -u dev -e … ; now runs directly
# 0.91: the own server keeps the IPA as ONE file (/var/lib/meowtok/tiktok/<name>, streamed with Range support);
# only the feed is a "key" (/var/lib/meowtok/releases/releases.json). No chunks any more.
KVPUT() {
  local key="$1"
  if [[ ! "$key" =~ ^[A-Za-z0-9._/-]+$ ]] || [[ "$key" == *..* ]] || [[ "$key" == /* ]]; then
    echo "bad key: $key" >&2; return 1
  fi
  local qkey
  printf -v qkey '%q' "$key"
  local i
  for i in 1 2 3; do
    ssh "${SSHK[@]}" "$SRV" "set -e; f=\"/var/lib/meowtok/releases/\"$qkey; mkdir -p \"\$(dirname \"\$f\")\"; cat > \"\$f.up\"; chown meowtok:meowtok \"\$f.up\"; mv \"\$f.up\" \"\$f\"" < "$2" && return 0
    echo "  retry $i for $1"; sleep $((i * 3))
  done
  return 1
}

[ -f "$IPA" ] || { echo "no file: $IPA"; exit 1; }
[ -f "$OUT/releases.json" ] || { echo "release/out/releases.json missing — fetch the live feed first"; exit 1; }
WIPA="$(realpath "$IPA")"
rm -rf "$CH"; mkdir -p "$CH"

# 1. Version, SHA-256 and chunks (python in WSL: reads Info.plist from the zip, splits the file).
META="$(WSL python3 -I - "$WIPA" "$WSLROOT/patcher/release/out/tiktok-chunks" <<'EOF'
import hashlib, json, plistlib, sys, zipfile
ipa, out = sys.argv[1:3]
z = zipfile.ZipFile(ipa)
info = next(n for n in z.namelist() if n.count("/") == 2 and n.startswith("Payload/") and n.endswith(".app/Info.plist"))
pl = plistlib.loads(z.read(info))
assert pl["CFBundleIdentifier"] == "com.zhiliaoapp.musically", pl["CFBundleIdentifier"]
ver = pl["CFBundleShortVersionString"]
CH = 24 * 1024 * 1024
h = hashlib.sha256(); size = 0; n = 0
with open(ipa, "rb") as f:
    while True:
        b = f.read(CH)
        if not b: break
        h.update(b); size += len(b)
        n += 1   # 0.91: no chunks on the own server, only the hash
open(f"{out}/meta", "w").write(json.dumps({"size": size, "chunks": n}))
print(json.dumps({"version": ver, "size": size, "chunks": n, "sha256": h.hexdigest()}))
EOF
)" || { echo "reading the IPA failed"; exit 1; }
echo "$META"
VER="$(echo "$META" | sed 's/.*"version": "\([^"]*\)".*/\1/')"
N="$(echo "$META" | sed 's/.*"chunks": \([0-9]*\).*/\1/')"
SHA="$(echo "$META" | sed 's/.*"sha256": "\([0-9a-f]*\)".*/\1/')"
if [[ ! "$VER" =~ ^[0-9]+(\.[0-9]+){1,3}$ ]]; then
  echo "invalid TikTok CFBundleShortVersionString: $VER" >&2; exit 1
fi
if [[ ! "$SHA" =~ ^[0-9a-f]{64}$ ]]; then
  echo "invalid SHA-256 digest: $SHA" >&2; exit 1
fi
NAME="TikTok-$VER.ipa"

# 2. The whole file (rsync resumes a dropped upload), checked by SHA-256 on the server, then renamed into
#    place: the file is only served once it is complete and correct.
for i in 1 2 3; do
  rsync -e "ssh ${SSHK[*]}" --partial --inplace -t "$IPA" "$SRV:/var/lib/meowtok/tiktok/.$NAME.up" && break
  echo "  retry $i"; sleep $((i * 5))
done
printf -v QNAME '%q' "$NAME"
printf -v QSHA '%q' "$SHA"
ssh "${SSHK[@]}" "$SRV" "set -e; cd /var/lib/meowtok/tiktok; printf '%s  .%s.up\n' $QSHA $QNAME | sha256sum -c --quiet; chown meowtok:meowtok \".$NAME.up\"; mv \".$NAME.up\" $QNAME" \
  || { echo "upload/checksum failed"; exit 1; }

# 3. Feed: asset on every release built for this TikTok version.
echo "$META" > "$CH/info.json"
WSL python3 -I - "$WSLROOT/patcher/release/out" "$NAME" "$BASE" <<'EOF' || exit 1
import json, sys
out, name, base = sys.argv[1:4]
info = json.load(open(f"{out}/tiktok-chunks/info.json"))
path = f"{out}/releases.json"
feed = json.load(open(path, encoding="utf-8"))
asset = {"id": 0, "name": name, "size": info["size"], "browser_download_url": f"{base}/tiktok/{name}",
         "digest": "sha256:" + info["sha256"]}
n = 0
for r in feed:
    if f"tiktok: {info['version']}" in (r.get("body") or ""):
        r["assets"] = [a for a in r["assets"] if a["name"] != name] + [dict(asset, id=r["id"] % 10**9 + 7)]
        n += 1
json.dump(feed, open(path, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
# 0.90: a record of the uploaded file, so the next --stage links it even when no release carries it yet
# (a NEW TikTok version: the mod for it is staged after the upload).
import os
os.makedirs(f"{out}/tiktok-assets", exist_ok=True)
json.dump(asset, open(f"{out}/tiktok-assets/{name}.json", "w", encoding="utf-8"), indent=1)
print(f"{name}: added to {n} release(s); record saved for --stage")
EOF
KVPUT "releases.json" "$OUT/releases.json" || exit 1
rm -rf "$CH"
echo "published $NAME -> $BASE/tiktok/$NAME"
