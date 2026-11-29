#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#
# Publishes the current sources to the owner's own Forgejo (git.github.com/m3owmeres/MeowTok, repo meowtok/MeowTok).
# Replaces the old GitHub flow (the GitHub account was removed). Run after every release:
#   bash tools/git-sync.sh
#
# What goes out: src/ (incl. the mod's own assets), patcher/, server/ code, build scripts, tools/.
# What NEVER goes out: TikTok's files/IPAs, build outputs, the server's real IP (-> YOUR_SERVER_IP),
# any secret/token/key, the private release-signing key (it lives only in ~/.config/meowtok), and
# internal notes (PROJECT_CONTEXT / HANDOFF / CLAUDE.md).
#
# Transport: git.github.com/m3owmeres/MeowTok over HTTPS once its DNS exists; until then an SSH tunnel to the
# server's local Forgejo (127.0.0.1:3000). The push token is read from the server at push time
# and never written to disk or into a stored git remote.
# 2.1.12 (owner: «сделай, что если я бету в открытый выкладываю, то она выкладывается и на гит»):
#   bash tools/git-sync.sh --stash vX.Y.Z   (prepare-release.sh --publish runs it) — the same clean export of THIS
#     tree is packed and put on the server, in /var/lib/meowtok/git-pending/X.Y.Z.tar.gz (not served to anyone). When
#     that version reaches the public feed — the owner's button in Meow Patcher or --promote — the server itself commits
#     it to its Forgejo and pushes (server/vps/git-publish.py, run by meowtok-gitpublish.path). The PC can be off.
#   bash tools/git-sync.sh                  — the old way, by hand, for the current version once it is public.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODE="${1:-push}"
# 2.1.19: the git history was rebuilt on the server (no old nickname, no leaked files). The old push-from-this-PC mode
# would push the stale local history back, so only --stash is left; the server commits and pushes (git-publish.py).
if [ "$MODE" != "--stash" ]; then echo "use: bash tools/git-sync.sh --stash vX.Y.Z (the server publishes it)"; exit 1; fi
E="$ROOT/github-export"                      # keeps the existing git history + tags
if [ "$MODE" = "--stash" ]; then
  E="$(mktemp -d)"; trap 'rm -rf "$E"' EXIT
  mkdir -p "$E/.git"                         # a marker only: the export below keeps .git untouched
  for f in PRIVACY.md .gitignore; do [ -f "$ROOT/github-export/$f" ] && cp "$ROOT/github-export/$f" "$E/"; done
fi
SERVER_IP="YOUR_SERVER_IP"
SSH_KEY="$HOME/.ssh/meowtok_server"
REPO_PATH="meowtok/MeowTok.git"
VERSION="$(grep -i '^Version:' "$ROOT/src/control" | awk '{print $2}')"
[ -d "$E/.git" ] || { echo "github-export/.git missing — first publish is done by hand"; exit 1; }
if [ "$MODE" = "--stash" ]; then
  [ "${2:-v$VERSION}" = "v$VERSION" ] || { echo "ABORT: the tree is $VERSION, asked for ${2}"; exit 1; }
else

# Owner 2026-11-21: «бета версии не выкладывай туда» — the repo is public, so only versions already in the
# PUBLIC patcher feed go out. A beta waits until the owner promotes it (--promote vX), then run this again.
PUBLIC_TAGS="$(curl -sf --max-time 20 https://github.com/m3owmeres/MeowTok/releases.json | python3 -I -c 'import sys,json; print(" ".join(r.get("tag_name","") for r in json.load(sys.stdin)))')" \
  || { echo "ABORT: can't read the public feed — not publishing"; exit 1; }
case " $PUBLIC_TAGS " in
  *" v$VERSION "*) ;;
  *) echo "SKIP: v$VERSION is not in the public patcher yet (beta) — the git gets it after --promote v$VERSION"; exit 0;;
esac
fi

# Fresh copy of the sources, keeping the repo's own legal/doc files + .git.
# 2.1.1: the legal set comes from the project root (GPL-3 + §7 terms, owner @m3owmeres — ТЗ §3), every sync;
# the old source-available files (EULA / TERMS, the previous owner name) are gone. PRIVACY.md and .gitignore are the repo's own.
find "$E" -mindepth 1 -maxdepth 1 ! -name .git ! -name PRIVACY.md ! -name .gitignore -exec rm -rf {} +
cp "$ROOT"/{LICENSE,COPYRIGHT,NOTICE,TRADEMARKS.md,CONTRIBUTING.md,CODE_OF_CONDUCT.md,SECURITY.md,README.md,AI_NOTICE.md} "$E/"
rsync -a --exclude '.theos' --exclude '*.o' --exclude '*.dylib' --exclude '*.ipa' --exclude '*.zip' --exclude '*.deb' \
      --exclude '*.log' --exclude 'packages/' --exclude 'release/out/' --exclude 'release/server-archive-*' \
      --exclude 'release/repo/' --exclude 'node_modules' --exclude '*.p12' --exclude '*.mobileprovision' --exclude '*.a2s' \
      --exclude '.write-token*' --exclude '*token*' --exclude '.wrangler' --exclude '.env' --exclude '.env.*' --exclude '*.pem' \
      --exclude '*.key' --exclude '.dev.vars' --exclude 'wrangler-account.json' --exclude '.last-release' \
      --exclude '__pycache__' --exclude '*.pyc' \
      "$ROOT/src" "$ROOT/patcher" "$ROOT/server" "$ROOT/tools" "$E/"
# 2.1.8 (security report: two badge write tokens and Cloudflare / Apple data were in the public repo): no dot-files of
# the server folders at all, whatever their name.
find "$E/server" -name '.*' -not -name '.gitignore' -exec rm -rf {} + 2>/dev/null || true
mkdir -p "$E/build" && cp "$ROOT"/build/{build.sh,repack.sh,info-additions.plist,appicon.png} "$E/build/" \
     && cp -r "$ROOT/build/icons" "$E/build/" 2>/dev/null || true
# Full project: the mod's own assets stay in. The private signing key is never in the tree anyway.
rm -f "$E/tools/github-sync.sh"
# 2.1.19 (owner: «в гите поменяй @m3owmeres на @m3owmeres»): the old nickname never goes out. The COPYRIGHT passage about
# the change becomes one line; every other mention (comments, the old GitHub helper's default) is the new name.
rm -f "$E/patcher/release/setup-repos.sh"
python3 -I - "$E" <<'PY'
import os, re, sys
root = sys.argv[1]
cp = os.path.join(root, "COPYRIGHT")
if os.path.exists(cp):
    s = open(cp, encoding="utf-8").read()
    s = re.sub(r"Авторство и доп\. условия: ранее проект вёлся под юзернеймом @m3owmeres;.*?переданы @m3owmeres\.",
               "Автор и владелец проекта: @m3owmeres (m3owmeres).", s, flags=re.S)
    open(cp, "w", encoding="utf-8").write(s)
for d, _, fs in os.walk(root):
    if "/.git" in d: continue
    for f in fs:
        p = os.path.join(d, f)
        try: s = open(p, encoding="utf-8").read()
        except (UnicodeDecodeError, OSError): continue
        if "m3owmeres" not in s: continue
        s = re.sub(r";?\s*", "", s)
        s = s.replace("@m3owmeres", "@m3owmeres").replace("@m3owmeres", "@m3owmeres").replace("m3owmeres", "m3owmeres").replace("m3owmeres", "m3owmeres")
        open(p, "w", encoding="utf-8").write(s)
PY
if grep -rIl 'm3owmeres' "$E" --exclude-dir=.git | grep -q .; then echo "ABORT: the old nickname is still in the export"; exit 1; fi
# Server IP -> placeholder, everywhere.
grep -rIl "$SERVER_IP" "$E" --exclude-dir=.git | xargs -r sed -i "s/${SERVER_IP//./\\.}/YOUR_SERVER_IP/g"

# Secret guard: abort on anything that looks like a credential or private key.
if grep -rInE 'BEGIN [A-Z ]*PRIVATE KEY|ghp_[A-Za-z0-9]{20,}|[0-9]{8,10}:AA[A-Za-z0-9_-]{30,}|sk-[A-Za-z0-9]{20,}|icloud\.com|privaterelay\.appleid\.com|"account[_]id"|WRITE[_]TOKENS=[^"$ []' "$E" --exclude-dir=.git \
   || find "$E" -path "$E/.git" -prune -o \( -name '.write-token*' -o -name '.wrangler' -o -name 'wrangler-account.json' -o -name '*.pem' \) -print | grep -q .; then
  echo "ABORT: something that looks like a secret is in the export"; exit 1
fi

# Copyright line on every own source file.
python3 -I - "$E" <<'PY'
import os, sys
root = sys.argv[1]
for d, _, fs in os.walk(root):
    if '/.git' in d: continue
    for f in fs:
        p = os.path.join(d, f); ext = os.path.splitext(f)[1]
        c = '//' if ext in ('.x', '.xm', '.m', '.h', '.mm', '.c', '.cpp', '.swift', '.js', '.mjs') else '#' if ext in ('.sh', '.py') else None
        if not c: continue
        s = open(p, encoding='utf-8', errors='surrogateescape').read()
        if 'credit @m3owmeres if you reuse' in s or 'All rights reserved. Source-available' in s: continue
        mark = c + ' MeowTok — © 2025-2026 @m3owmeres (m3owmeres). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @m3owmeres if you reuse this code.\n'
        if s.startswith('#!'): i = s.index('\n') + 1; s = s[:i] + mark + s[i:]
        else: s = mark + s
        open(p, 'w', encoding='utf-8', errors='surrogateescape').write(s)
PY

if [ "$MODE" = "--stash" ]; then
  PACK="$(mktemp --suffix=.tar.gz)"
  tar -C "$E" --exclude=.git -czf "$PACK" .
  ssh -o BatchMode=yes -o ConnectTimeout=15 -i "$SSH_KEY" "root@$SERVER_IP" 'mkdir -p /var/lib/meowtok/git-pending && chmod 700 /var/lib/meowtok/git-pending'
  scp -q -o BatchMode=yes -i "$SSH_KEY" "$PACK" "root@$SERVER_IP:/var/lib/meowtok/git-pending/$VERSION.tar.gz.part"
  ssh -o BatchMode=yes -i "$SSH_KEY" "root@$SERVER_IP" "mv /var/lib/meowtok/git-pending/$VERSION.tar.gz.part /var/lib/meowtok/git-pending/$VERSION.tar.gz"
  echo "git export of $VERSION is on the server ($(du -h "$PACK" | cut -f1)); it goes to git.github.com/m3owmeres/MeowTok when v$VERSION is public"
  rm -f "$PACK"
  exit 0
fi

cd "$E"
git add -A
if git diff --cached --quiet && [ "$(git tag -l "v$VERSION")" = "v$VERSION" ]; then
  echo "nothing new to publish"; exit 0
fi
git -c user.name='m3owmeres (m3owmeres)' -c user.email='noreply@github.com/m3owmeres/MeowTok' commit -q -m "MeowTok $VERSION

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" || echo "(no file changes; tagging/pushing anyway)"
git tag -f "v$VERSION" >/dev/null

# --- push ---------------------------------------------------------------------
TOKEN="$(ssh -o BatchMode=yes -o ConnectTimeout=10 -i "$SSH_KEY" "root@$SERVER_IP" \
         'grep -E "^FORGEJO_TOKEN=" /etc/meowtok/forgejo-admin.env | cut -d= -f2-')"
[ -n "$TOKEN" ] || { echo "ABORT: could not read push token from server"; exit 1; }

push_to () { git push -q "$1" HEAD:main && git push -q -f "$1" "v$VERSION"; }

if curl -sf -o /dev/null --max-time 10 https://git.github.com/m3owmeres/MeowTok/api/healthz 2>/dev/null; then
  echo "pushing over https://git.github.com/m3owmeres/MeowTok …"
  push_to "https://meowtok:${TOKEN}@git.github.com/m3owmeres/MeowTok/${REPO_PATH}"
else
  echo "git.github.com/m3owmeres/MeowTok has no DNS yet — pushing through an SSH tunnel to the server's Forgejo …"
  ssh -o BatchMode=yes -o ExitOnForwardFailure=yes -i "$SSH_KEY" -f -N -L 3300:127.0.0.1:3000 "root@$SERVER_IP"
  TUN_PID=$(pgrep -f 'ssh.*3300:127.0.0.1:3000' | head -1)
  trap '[ -n "${TUN_PID:-}" ] && kill "$TUN_PID" 2>/dev/null || true' EXIT
  sleep 1
  push_to "http://meowtok:${TOKEN}@127.0.0.1:3300/${REPO_PATH}"
fi
echo "published MeowTok $VERSION to git.github.com/m3owmeres/MeowTok (meowtok/MeowTok)"
