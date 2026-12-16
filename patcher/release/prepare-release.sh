#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Detects a new MeowTok build and publishes it to the MeowTok releases server (Cloudflare Worker + KV,
# server/releases-worker) that Meow Patcher reads. Run on Linux (needs node/npx + wrangler login):
#   bash patcher/release/prepare-release.sh            # check: is the current build new?
#   bash patcher/release/prepare-release.sh --stage    # build mod package + patcher IPA, run tests, stage
#                                                      #   release/out/beta.json (nothing uploaded)
#   bash patcher/release/prepare-release.sh --publish  # upload staged files + beta feed (+ manifest)
#   bash patcher/release/prepare-release.sh --promote vX.Y.Z   # beta release -> public feed, with its notes
#   bash patcher/release/prepare-release.sh --patcher-public    # the staged Meow Patcher -> public feed (banner); --publish does it too
# Every build goes to the BETA feed first (owner's rule, 2026-11-13): only testers with a token see it in the
# patcher's «Бета» tab. The public feed gets it only with the owner's consent — he presses «В открытый патчер»
# in the app (server-side promote) or says so, then --promote. Never a TikTok binary here (upload-tiktok.sh).
set -u
BASE="${MEOWTOK_RELEASES_BASE:-https://api.github.com/repos/m3owmeres/MeowTok}"   # 0.91: own server (server/vps), Cloudflare KV hit its daily limit
# The server (server/vps/server.mjs) keeps the old KV keys as files under /var/lib/meowtok/releases/<key>.
SRV="${MEOWTOK_SERVER:-root@YOUR_SERVER_IP}"
SSHK=(-i "$HOME/.ssh/meowtok_server" -o BatchMode=yes -o ConnectTimeout=20)
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
WSLROOT="$ROOT"   # was /mnt/d/Claudetok (WSL); now native Linux
WORKER="$ROOT/server/releases-worker"
MODE="${1:-check}"
IPA="$ROOT/build/out/MeowTok.ipa"
OUT="$HERE/out"
STATE="$HERE/.last-release"
WSL() { "$@"; }   # was: wsl -d Ubuntu-24.04 -u dev -e … ; now runs directly
# Owner 2026-11-15: «удаляй с сервера старые ненужные обновы, с которых 10 версий прошло» — after every publish /
# promote only the newest 10 releases of each feed stay; release packages nothing kept points to are removed
# (server/vps/prune.py; the mod's emoji fonts and other non-release files are never touched).
PRUNE() {
  local i
  for i in 1 2 3; do
    scp -q "${SSHK[@]}" "$ROOT/server/vps/prune.py" "$SRV:/opt/meowtok/server/vps/prune.py" &&
      ssh "${SSHK[@]}" "$SRV" "python3 /opt/meowtok/server/vps/prune.py --apply 10 | grep -v '^  '; chown -R meowtok:meowtok /var/lib/meowtok/releases" && return 0
    sleep 6
  done
  echo "WARNING: pruning old releases failed (the release itself is published)"
}

# Atomic write of one key on the server (upload to <key>.up, then rename), owned by the service user.
KVPUT() {
  local key="$1"
  if [[ ! "$key" =~ ^[A-Za-z0-9._/-]+$ ]] || [[ "$key" == *..* ]] || [[ "$key" == /* ]]; then
    echo "bad key: $key" >&2; return 1
  fi
  local qkey
  printf -v qkey '%q' "$key"
  local i
  for i in 1 2 3; do
    ssh "${SSHK[@]}" "$SRV" "set -e; f=\"/var/lib/meowtok/releases/\"$qkey; mkdir -p \"\$(dirname \"\$f\")\"; cat > \"\$f.up\"; chown -R meowtok:meowtok /var/lib/meowtok/releases; mv \"\$f.up\" \"\$f\"" < "$2" && return 0
    echo "  retry $i for $1"; sleep $((i * 3))
  done
  return 1
}
# Live feeds into out/ before anything is changed: the owner may have promoted a beta from the app meanwhile.
PULL() {
  curl -sf "$BASE/releases.json" -o "$OUT/releases.json" || { echo "can't read the live public feed"; exit 1; }
  # 0.84: wrangler prints its errors (a missing key on the first beta) to stdout — only real JSON is kept;
  # «not found» means no beta feed yet (an empty one), anything else stops the release.
  local raw
  raw="$(ssh "${SSHK[@]}" "$SRV" "cat /var/lib/meowtok/releases/beta/releases.json 2>/dev/null || echo '404: Not Found'" 2>&1)"
  # Wrangler may put warnings (e.g. «Proxy environment variables detected») before the JSON: start at the
  # first line that opens the array.
  local feed
  feed="$(printf '%s' "$raw" | python3 -I -c "
import json, sys
lines = sys.stdin.read().split('\n')
i = next(n for n, l in enumerate(lines) if l.startswith('['))
s = '\n'.join(lines[i:])
json.loads(s)
sys.stdout.write(s)" 2>/dev/null)"
  if [ -n "$feed" ]; then
    printf '%s' "$feed" > "$OUT/beta.json"
  elif printf '%s' "$raw" | grep -q "404: Not Found"; then
    echo "[]" > "$OUT/beta.json"
  else
    echo "can't read the beta feed:"; printf '%s\n' "$raw" | tail -5; exit 1
  fi
}

# Meow Patcher is ALWAYS public (owner 2026-11-14: «версии патчера выпускай всегда в общий доступ, чтобы новый
# патчер все по баннеру могли скачать»). The banner takes the first PUBLIC release whose «patcher:» is newer than the
# installed app and links straight to its MeowPatcher-*.ipa, so the new IPA goes to the public files/ and the TOP
# public release gets it (asset + «patcher:» line). The MOD is not promoted by this — it stays beta-first.
PATCHER_PUBLIC() {
  local f="$OUT/MeowPatcher-$PVERSION.ipa"
  [ -f "$f" ] || { echo "no $f — run --stage first"; return 1; }
  PULL
  WSL python3 -I - "$WSLROOT/patcher/release/out" "$PVERSION" "$BASE" <<'PYEOF' || return 1
import hashlib, json, re, sys
out, pver, base = sys.argv[1:4]
name = f"MeowPatcher-{pver}.ipa"
data = open(f"{out}/{name}", "rb").read()
asset = {"name": name, "size": len(data), "digest": "sha256:" + hashlib.sha256(data).hexdigest(),
         "browser_download_url": f"{base}/files/{name}"}
public = json.load(open(f"{out}/releases.json", encoding="utf-8"))
if not public: sys.exit("public feed is empty — promote a release first")
top = public[0]
old = next((a for a in top["assets"] if a["name"].startswith("MeowPatcher-")), None)
if old: asset["id"] = old.get("id", 0); top["assets"][top["assets"].index(old)] = {**old, **asset}
else:   asset["id"] = len(data) % 10**9; top["assets"].append(asset)
body = top.get("body") or ""
body = re.sub(r"(?m)^patcher:.*$", f"patcher: {pver}", body) if re.search(r"(?m)^patcher:", body) else body + f"\npatcher: {pver}"
top["body"] = body
json.dump(public, open(f"{out}/releases.json", "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print(f"public: {top['tag_name']} now offers {name}")
PYEOF
  KVPUT "files/MeowPatcher-$PVERSION.ipa" "$f" || return 1
  KVPUT "releases.json" "$OUT/releases.json" || return 1
  echo "Meow Patcher $PVERSION is public (banner) -> $BASE/files/MeowPatcher-$PVERSION.ipa"
}

VERSION="$(grep -i '^Version:' "$ROOT/src/control" | awk '{print $2}')"
PVERSION="$(grep -i '^Version:' "$ROOT/patcher/control" | awk '{print $2}')"

case "$MODE" in
  check|--stage|--publish)
    [ -f "$IPA" ] || { echo "no build: $IPA (build.sh + repack.sh first)"; exit 1; }
    # Identity of a build = hash of the injected dylib (the IPA itself also changes with unrelated repacks).
    BUILD_ID="$(unzip -p "$IPA" 'Payload/*.app/Frameworks/MeowTok.dylib' | sha256sum | cut -c1-16)"
    LAST_ID="$(cut -d' ' -f1 "$STATE" 2>/dev/null)"
    LAST_TAG="$(cut -d' ' -f2 "$STATE" 2>/dev/null)"
    TAG="v$VERSION"
    [ "$BUILD_ID" != "$LAST_ID" ] && [ "${LAST_TAG%%-*}" = "$TAG" ] && TAG="v$VERSION-$(date +%Y%m%d%H%M)"
    ;;
esac

case "$MODE" in
  check)
    if [ "$BUILD_ID" = "$LAST_ID" ]; then echo "build $BUILD_ID already released as $LAST_TAG"; exit 0; fi
    echo "NEW BUILD: dylib $BUILD_ID (last: ${LAST_TAG:-none}) -> would release $TAG (beta)"
    echo "next: bash patcher/release/prepare-release.sh --stage"
    ;;
  --stage)
    WSL bash "$WSLROOT/patcher/release/make-mod-package.sh" || exit 1
    WSL bash "$WSLROOT/patcher/scripts/build-patcher.sh" || exit 1
    WSL bash "$WSLROOT/patcher/tests/run-tests.sh" | tail -1 | grep -q "ALL TESTS PASSED" \
      || { echo "patch tests failed — not staging"; exit 1; }
    cp "$ROOT/patcher/packages/com.m3owmeres.meowpatcher_$PVERSION.ipa" "$OUT/MeowPatcher-$PVERSION.ipa" || exit 1
    PULL
    WSL python3 -I - "$WSLROOT/patcher/release/out" "$TAG" "$VERSION" "$PVERSION" "$BASE" <<'EOF' || exit 1
import hashlib, json, sys, time, zipfile
out, tag, ver, pver, base = sys.argv[1:6]
mod = f"meowtok-mod-{ver}.zip"
tiktok = json.loads(zipfile.ZipFile(f"{out}/{mod}").read("mod.json"))["tiktok"]
def asset(name):
    data = open(f"{out}/{name}", "rb").read()
    return {"id": int(time.time() * 1000) % 10**9 + len(name), "name": name, "size": len(data),
            "browser_download_url": f"{base}/beta/files/{name}",
            "digest": "sha256:" + hashlib.sha256(data).hexdigest()}
beta = json.load(open(f"{out}/beta.json", encoding="utf-8"))
public = json.load(open(f"{out}/releases.json", encoding="utf-8"))
beta = [r for r in beta if r["tag_name"] != tag]
# Keep the TikTok IPA link (upload-tiktok.sh) for a mod built for the same TikTok version.
tk = next((x for r in beta + public if f"tiktok: {tiktok}" in (r.get("body") or "") for x in r["assets"]
           if x["name"] == f"TikTok-{tiktok}.ipa"), None)
if tk is None:   # 0.90: uploaded by upload-tiktok.sh but no release links it yet (a new TikTok version)
    import os
    rec = f"{out}/tiktok-assets/TikTok-{tiktok}.ipa.json"
    if os.path.exists(rec): tk = json.load(open(rec, encoding="utf-8"))
if tk is None:
    print(f"NOTE: no TikTok {tiktok} IPA on the server yet — ask the owner whether to put one there (upload-tiktok.sh)")
# Owner 2026-11-22: clean changelogs — no «MeowTok X для TikTok Y. Не проверено на устройстве.» header, no bug-fix
# lines. The body holds only the machine lines until set-notes.py puts the «- …» list in front of them.
body = f"tiktok: {tiktok}\npatcher: {pver}"
# 1.2.5: CLD_BUILD goes with the release ("mod_build"): the public number is the owner's own and may be lower than a
# beta's (3.0 → betas 3.1–3.4 → public 3.1), so the patcher and the mod compare updates by the build.
import os, re as _re
_m = _re.search(r'#define\s+CLD_BUILD\s+(\d+)', open(os.path.join(os.path.dirname(out), "..", "..", "src", "Core", "CLDVersion.h")).read())
beta.insert(0, {"id": int(time.time()), "tag_name": tag, "name": f"MeowTok {ver}", "body": body,
                **({"mod_build": int(_m.group(1))} if _m else {}),
                "draft": False, "prerelease": True,
                "published_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                "html_url": base, "assets": [asset(mod), asset(f"MeowPatcher-{pver}.ipa")] + ([tk] if tk else [])})
json.dump(beta, open(f"{out}/beta.json", "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print(f"staged {tag} (beta): {mod}, MeowPatcher-{pver}.ipa (TikTok {tiktok})")
EOF
    echo "$BUILD_ID $TAG staged" > "$STATE"
    echo "notes: python3 -I patcher/release/set-notes.py $TAG notes.txt; then: prepare-release.sh --publish"
    ;;
  --publish)
    grep -q ' staged$' "$STATE" 2>/dev/null || { echo "nothing staged — run --stage first"; exit 1; }
    T="$(cut -d' ' -f2 "$STATE")"
    for f in "$OUT/meowtok-mod-$VERSION.zip" "$OUT/MeowPatcher-$PVERSION.ipa"; do
      KVPUT "beta/files/$(basename "$f")" "$f" || exit 1
    done
    KVPUT "install/manifest.plist" "$HERE/repo/install/manifest.plist" || exit 1
    KVPUT "i18n/notes.json" "$HERE/notes-i18n.json" || exit 1   # translation memory for promotes from the app
    KVPUT "beta/releases.json" "$OUT/beta.json" || exit 1   # last: testers see the release only now
    echo "$BUILD_ID $T" > "$STATE"
    echo "published $T to BETA. Public only with the owner's consent: --promote $T (or his button in the app)"
    # 2.1.12 (owner: «если я бету в открытый выкладываю, то она выкладывается и на гит»): this version's clean source
    # export waits on the server; the server pushes it to git.github.com/m3owmeres/MeowTok once the release is public.
    bash "$ROOT/tools/git-sync.sh" --stash "$T" || echo "WARN: the git export of $T did not reach the server (run: bash tools/git-sync.sh --stash $T)"
    PRUNE
    # The patcher itself always goes public (banner), whatever happens to the mod.
    PATCHER_PUBLIC || exit 1
    ;;
  --patcher-public)
    PATCHER_PUBLIC || exit 1
    ;;
  --promote)
    T="${2:?usage: prepare-release.sh --promote vX.Y.Z}"
    PULL
    WSL python3 -I - "$WSLROOT/patcher/release/out" "$T" "$BASE" <<'EOF' > "$OUT/promote.files" || exit 1
import copy, hashlib, json, os, sys, time
out, tag, base = sys.argv[1:4]
beta = json.load(open(f"{out}/beta.json", encoding="utf-8"))
public = json.load(open(f"{out}/releases.json", encoding="utf-8"))
rel = next((r for r in beta if r["tag_name"] == tag), None)
if rel is None: sys.exit(f"no {tag} in the beta feed")
if any(r["tag_name"] == tag for r in public): sys.exit(f"{tag} is already public")
pub = copy.deepcopy(rel)
pub.pop("promoted", None); pub.pop("promoted_at", None); pub["prerelease"] = False
for a in pub["assets"]:
    if "/beta/files/" not in a["browser_download_url"]: continue
    data = open(f"{out}/{a['name']}", "rb").read()   # the staged file must be the one testers got
    if "sha256:" + hashlib.sha256(data).hexdigest() != a["digest"]: sys.exit(f"{a['name']}: local file != beta digest")
    a["browser_download_url"] = f"{base}/files/{a['name']}"
    print(a["name"])
pub["published_at"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
for r in public:   # same-named files (the patcher IPA) now have the new bytes
    for a in r["assets"]:
        same = next((x for x in pub["assets"] if x["name"] == a["name"] and "/files/" in x["browser_download_url"]), None)
        if same: a["digest"], a["size"] = same["digest"], same["size"]
public.insert(0, pub)
rel["promoted"] = True; rel["promoted_at"] = pub["published_at"]
json.dump(public, open(f"{out}/releases.json", "w", encoding="utf-8"), ensure_ascii=False, indent=1)
json.dump(beta, open(f"{out}/beta.json", "w", encoding="utf-8"), ensure_ascii=False, indent=1)
EOF
    python3 -I "$HERE/apply-i18n.py" "$OUT/releases.json" || { echo "translate the lines above (notes-i18n.json) first"; exit 1; }
    while read -r f; do KVPUT "files/$f" "$OUT/$f" || exit 1; done < "$OUT/promote.files"
    KVPUT "releases.json" "$OUT/releases.json" || exit 1
    KVPUT "beta/releases.json" "$OUT/beta.json" || exit 1
    rm -f "$OUT/promote.files"
    echo "promoted $T -> $BASE/releases.json"
    PRUNE
    ;;
  *) echo "unknown mode: $MODE"; exit 2 ;;
esac
