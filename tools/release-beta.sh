#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# One command for a mod-only beta: build → sign → repack → the 8 checks → stage → notes → publish → SHA check.
# Prints only what matters (each step's result, failures with the tail of their log). Logs: build/release-logs/.
#   bash tools/release-beta.sh            # version from src/control, notes from build/notes-<version>.txt
#   bash tools/release-beta.sh --no-publish   # stops after the checks (nothing goes out)
#   bash tools/release-beta.sh --from-stage   # the build already passed the checks: stage → notes → publish only
# The patcher is not rebuilt (it stays as published). Never edit src/ while this runs: a second make would replace the
# signed dylib.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
PUBLISH=1; FROM_STAGE=0
[ "${1:-}" = "--no-publish" ] && PUBLISH=0
[ "${1:-}" = "--from-stage" ] && FROM_STAGE=1
VER="$(grep -i '^Version:' src/control | awk '{print $2}')"
IPA_IN="${MEOWTOK_TIKTOK_IPA:-$HOME/work/TikTok_v47.9.0.ipa}"
L="$ROOT/build/release-logs/$VER"; mkdir -p "$L"
SSHK=(-i "$HOME/.ssh/meowtok_server" -o BatchMode=yes -o ConnectTimeout=20)
fail() { echo "FAIL: $1"; [ -f "$2" ] && tail -25 "$2"; exit 1; }
step() { printf '%-10s' "$1"; }

[ -f "build/notes-$VER.txt" ] || [ $PUBLISH = 0 ] || fail "no build/notes-$VER.txt" /dev/null
if [ $FROM_STAGE = 0 ]; then
step build;   distrobox enter meowtok -- bash build/build.sh > "$L/build.log" 2>&1 || fail build "$L/build.log"; echo ok
step safari;  bash build/build-safari-ext.sh > "$L/safari.log" 2>&1 || fail safari "$L/safari.log"; echo ok
step sign;    bash tools/sign-build.sh > "$L/sign.log" 2>&1 || fail sign "$L/sign.log"; echo ok
step repack;  distrobox enter meowtok -- bash build/repack.sh "$IPA_IN" > "$L/repack.log" 2>&1 || fail repack "$L/repack.log"; echo ok
bad=0
for v in check-load verify-output verify-auth verify-stageb verify-stagec verify-streak verify-download verify-blur; do
  distrobox enter meowtok -- bash "tools/analysis/$v.sh" > "$L/$v.log" 2>&1; rc=$?
  f=$(grep -c -i "FAIL" "$L/$v.log")
  if [ $rc -ne 0 ] || [ "$f" -ne 0 ]; then echo "check $v: exit=$rc fails=$f"; tail -8 "$L/$v.log"; bad=1; fi
done
[ $bad = 0 ] || fail "checks" /dev/null
echo "checks    8/8 ok"
else
  [ -f "$L/verify-blur.log" ] && ! grep -qi FAIL "$L"/check-load.log "$L"/verify-*.log || fail "no passed checks for $VER in $L" /dev/null
  echo "checks    taken from the earlier run"
fi
[ $PUBLISH = 1 ] || { echo "built $VER, not published (--no-publish)"; exit 0; }

# The mod-only copy of prepare-release.sh: no patcher build, the patcher stays as published.
MO="patcher/release/.prepare-release-modonly.sh"
grep -v 'patcher/scripts/build-patcher.sh' patcher/release/prepare-release.sh | awk 'BEGIN{inpub=0} /^  --publish\)/{inpub=1} inpub && /PATCHER_PUBLIC \|\| exit 1/ {sub(/PATCHER_PUBLIC \|\| exit 1/, ": # mod-only: patcher stays as published"); } /^    ;;/{inpub=0} {print}' > "$MO"
trap 'rm -f "$MO"' EXIT
step stage
ok=0; for i in 1 2 3; do
  distrobox enter meowtok -- env -u http_proxy -u https_proxy -u HTTP_PROXY -u HTTPS_PROXY -u all_proxy -u ALL_PROXY bash "$MO" --stage > "$L/stage.log" 2>&1 && { ok=1; break; }; sleep 3
done
[ $ok = 1 ] || fail stage "$L/stage.log"; echo ok; grep -E "^NOTE" "$L/stage.log"
step notes;   python3 -I patcher/release/set-notes.py "v$VER" "build/notes-$VER.txt" > "$L/notes.log" 2>&1 || fail notes "$L/notes.log"; tail -1 "$L/notes.log"
step publish
ok=0; for i in 1 2 3; do bash "$MO" --publish > "$L/publish.log" 2>&1 && { ok=1; break; }; sleep 5; done
[ $ok = 1 ] || fail publish "$L/publish.log"; echo ok
LOCAL="$(sha256sum "patcher/release/out/meowtok-mod-$VER.zip" | cut -d' ' -f1)"
REMOTE="$(ssh "${SSHK[@]}" root@YOUR_SERVER_IP "sha256sum /var/lib/meowtok/releases/beta/files/meowtok-mod-$VER.zip" | cut -d' ' -f1)"
[ "$LOCAL" = "$REMOTE" ] || fail "SHA differs: local $LOCAL server $REMOTE" /dev/null
echo "published $VER to beta, SHA ${LOCAL:0:8}… matches on the server"
