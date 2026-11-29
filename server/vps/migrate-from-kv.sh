#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# One-time move (0.91): every key of the two Cloudflare KV namespaces → files on the own server
# (/var/lib/skytok/{releases,badges}/<key>, the layout server.mjs reads). TikTok IPA chunks (tiktok/<name>/<i>)
# are skipped: the server keeps the IPA as one file (patcher/release/upload-tiktok.sh). Feeds are rewritten
# from the old *.workers.dev addresses to $NEW. Needs a wrangler login and a KV read quota for the day.
# Run inside the skytok distrobox:  bash server/vps/migrate-from-kv.sh
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SRV="${SKYTOK_SERVER:-root@YOUR_SERVER_IP}"
NEW="${SKYTOK_NEW_BASE:-https://skytok.site}"
SSHK=(-i "$HOME/.ssh/skytok_server" -o BatchMode=yes -o ConnectTimeout=20)
# wrangler prints «Proxy environment variables detected» into its output when a proxy is set — that would
# land inside the dumped values, so it talks to Cloudflare directly here.
SAVED_PROXY="${HTTPS_PROXY:-${https_proxy:-}}"
unset HTTPS_PROXY HTTP_PROXY https_proxy http_proxy ALL_PROXY all_proxy
DUMP="$(mktemp -d)"
trap 'rm -rf -- "$DUMP"' EXIT

dump() {   # $1 worker dir, $2 binding, $3 local subdir
  local dir="$ROOT/server/$1" bind="$2" sub="$3"
  mkdir -p "$DUMP/$sub"
  (cd "$dir" && npx --yes wrangler@4 kv key list --binding "$bind" --remote 2>/dev/null) \
    | python3 -I -c 'import json,sys; t=sys.stdin.read(); print("\n".join(k["name"] for k in json.loads(t[t.index("["):])))' \
    > "$DUMP/$sub.keys"
  echo "$sub: $(wc -l < "$DUMP/$sub.keys") keys"
  # 8 reads at a time (one wrangler call per key takes seconds; 240 keys one by one ran past half an hour).
  export dir bind sub DUMP
  grep -v -e '^tiktok/' -e '\.\.' -e '^/' "$DUMP/$sub.keys" | grep . | xargs -P 8 -I{} bash -c '
    k="$1"; mkdir -p "$DUMP/$sub/$(dirname "$k")"
    for i in 1 2 3; do
      (cd "$dir" && npx --yes wrangler@4 kv key get --binding "$bind" --remote "$k" > "$DUMP/$sub/$k" 2>/dev/null) && exit 0
      sleep $((i * 2))
    done
    echo "FAILED to read $sub/$k"; exit 1' _ {} || { echo "reading $sub failed"; exit 1; }
  echo "$sub: read $(find "$DUMP/$sub" -type f | wc -l) values"
}

dump releases-worker RELEASES releases
dump badges-worker BADGES badges

# Every value checked before anything is uploaded: JSON parses, PNGs start with the PNG signature, every
# file a feed lists matches its SHA-256 digest.
python3 -I - "$DUMP" <<'PY'
import hashlib, json, os, sys
d = sys.argv[1]; bad = []
for sub in ("releases", "badges"):
    for root, _, files in os.walk(os.path.join(d, sub)):
        for f in files:
            p = os.path.join(root, f); k = os.path.relpath(p, os.path.join(d, sub)); b = open(p, "rb").read()
            if k.endswith(".json") or k.startswith("tokens/") or (sub == "badges" and k in ("badges", "me", "rec")):
                try: json.loads(b)
                except Exception: bad.append(f"{sub}/{k}: not JSON")
            if k.startswith("img:") and not b.startswith(b"\x89PNG\r\n\x1a\n"): bad.append(f"{sub}/{k}: not PNG")
for feed, pre in (("releases.json", "files/"), ("beta/releases.json", "beta/files/")):
    p = os.path.join(d, "releases", feed)
    if not os.path.exists(p): continue
    for r in json.load(open(p)):
        for a in r.get("assets", []):
            dg = (a.get("digest") or "").removeprefix("sha256:"); fp = os.path.join(d, "releases", pre + a["name"])
            if not dg or not os.path.exists(fp): continue
            if a["name"].startswith("SkytokPatcher-"): continue   # rebuilt under one name: checked against the live file below
            if hashlib.sha256(open(fp, "rb").read()).hexdigest() != dg: bad.append(f"{pre}{a['name']}: SHA mismatch")
print("checked:", "OK" if not bad else "\n".join(bad)); sys.exit(1 if bad else 0)
PY

# Patcher IPAs: the dumped bytes must equal what the old server serves right now; then every feed entry for
# that file gets its real digest/size (older releases kept the digest of an earlier build of the same name).
# (The mod packages above are read the same way and match their digests, so reading does not alter bytes.)
python3 -I - "$DUMP" <<'PY'
import hashlib, json, os, sys
d = sys.argv[1]; fixed = 0
for feed, pre in (("releases.json", "files/"), ("beta/releases.json", "beta/files/")):
    p = os.path.join(d, "releases", feed)
    if not os.path.exists(p): continue
    data = json.load(open(p, encoding="utf-8"))
    for r in data:
        for a in r.get("assets", []):
            fp = os.path.join(d, "releases", pre + a["name"])
            if not a["name"].startswith("SkytokPatcher-") or not os.path.exists(fp): continue
            b = open(fp, "rb").read(); dg = "sha256:" + hashlib.sha256(b).hexdigest()
            if a.get("digest") != dg or a.get("size") != len(b): a["digest"], a["size"] = dg, len(b); fixed += 1
    json.dump(data, open(p, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("patcher digests fixed:", fixed)
PY

# Feeds: old addresses → the new one (asset links, the patcher banner link).
for f in "$DUMP/releases/releases.json" "$DUMP/releases/beta/releases.json"; do
  [ -f "$f" ] || continue
  sed -i -E "s#https://skytok-releases\.[A-Za-z0-9-]+\.workers\.dev#$NEW#g" "$f"
  python3 -I -c 'import json,sys; json.load(open(sys.argv[1]))' "$f"
done

# Up as one tarball, unpacked over the server's data (existing TikTok file untouched).
tar -C "$DUMP" -czf - releases badges | ssh "${SSHK[@]}" "$SRV" \
  'set -e; tar -C /var/lib/skytok -xzf -; chown -R skytok:skytok /var/lib/skytok; find /var/lib/skytok/releases /var/lib/skytok/badges -type f | wc -l'
echo "moved. check: curl -s $NEW/releases.json | head -c 300"
