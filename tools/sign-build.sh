#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
#
# Signs the compiled MeowTok.dylib so a modified build is rejected on device.
# Run AFTER build.sh and BEFORE repack.sh:   bash tools/sign-build.sh
#
# What it does:
#   1. hashes the dylib's __TEXT sections with the mod's own hasher (host build of CLDMachHash.c)
#   2. ECDSA-P256 signs that digest with the private release key (kept OUTSIDE the repo)
#   3. writes MeowTokBuildHash + MeowTokBuildSignature into build/info-additions.plist, which
#      repack.sh merges into the app Info.plist; the mod verifies it at launch.
#
# The private key (~/.config/meowtok/release-signing.pem) never enters the repo or a build.
# Someone with the sources can read the check, but cannot produce a valid signature without it.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KEY="${MEOWTOK_SIGN_KEY:-$HOME/.config/meowtok/release-signing.pem}"
DYLIB="${1:-$ROOT/src/.theos/obj/arm64/MeowTok.dylib}"
PLIST="$ROOT/build/info-additions.plist"
TOOLDIR="$ROOT/tools/signtool"

[ -f "$KEY" ]   || { echo "ABORT: signing key not found at $KEY (generate it once, keep it out of the repo)"; exit 1; }
[ -f "$DYLIB" ] || { echo "ABORT: dylib not found ($DYLIB) — run build/build.sh first"; exit 1; }
[ -f "$PLIST" ] || { echo "ABORT: $PLIST missing"; exit 1; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

# 1. host hasher (same C as the mod) → hex digest
cc -O2 -o "$TMP/cld-machhash" "$TOOLDIR/machhash-main.c" "$ROOT/src/Features/Guard/CLDMachHash.c"
HEX="$("$TMP/cld-machhash" "$DYLIB")"
[ "${#HEX}" -eq 64 ] || { echo "ABORT: bad digest '$HEX'"; exit 1; }
echo "__TEXT sha256: $HEX"

# 2. sign the raw 32-byte digest with the EC key (ECDSA, X9.62 DER output)
printf '%s' "$HEX" | xxd -r -p > "$TMP/digest.bin"
[ "$(wc -c < "$TMP/digest.bin")" -eq 32 ] || { echo "ABORT: digest not 32 bytes"; exit 1; }
openssl pkeyutl -sign -inkey "$KEY" -in "$TMP/digest.bin" -out "$TMP/sig.der"
SIG_B64="$(base64 -w0 < "$TMP/sig.der")"
HASH_B64="$(printf '%s' "$HEX" | xxd -r -p | base64 -w0)"

# 3. write both keys into info-additions.plist (replace if already present)
python3 -I - "$PLIST" "$SIG_B64" "$HASH_B64" <<'PY'
import plistlib, sys
path, sig, h = sys.argv[1:4]
d = plistlib.load(open(path, 'rb'))
d['MeowTokBuildSignature'] = sig
d['MeowTokBuildHash'] = h
plistlib.dump(d, open(path, 'wb'))
print('wrote MeowTokBuildSignature / MeowTokBuildHash to', path)
PY

# 4. self-verify with the public half (catches a wrong key / corrupt plist before shipping)
PUB="$TMP/pub.pem"; openssl ec -in "$KEY" -pubout -out "$PUB" 2>/dev/null
if openssl pkeyutl -verify -pubin -inkey "$PUB" -in "$TMP/digest.bin" -sigfile "$TMP/sig.der" >/dev/null 2>&1; then
  echo "self-verify: OK"
else
  echo "ABORT: self-verify failed"; exit 1
fi
