#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Static verification of the repacked MeowTok.ipa.
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
IPA="${1:-$HOME/Claudetok/build/out/MeowTok.ipa}"
T="$(mktemp -d)"
unzip -q "$IPA" -d "$T"
APP="$(find "$T/Payload" -maxdepth 1 -name '*.app' | head -1)"
echo "app bundle: $(basename "$APP")"
EXE="$(python3 -I -c 'import plistlib,sys;print(plistlib.load(open(sys.argv[1],"rb"))["CFBundleExecutable"])' "$APP/Info.plist")"

echo
echo "== identity =="
python3 -I - "$APP/Info.plist" <<'PY'
import plistlib,sys
p=plistlib.load(open(sys.argv[1],'rb'))
for k in ("CFBundleIdentifier","CFBundleDisplayName","CFBundleName","MinimumOSVersion"):
    print(f"{k}: {p.get(k)}")
PY

echo
echo "== extensions removed? =="
[ -d "$APP/PlugIns" ] && echo "PlugIns STILL PRESENT: $(ls "$APP/PlugIns")" || echo "no PlugIns dir (OK)"

echo
echo "== injected tweak present? =="
find "$APP" -maxdepth 2 -name 'MeowTok.dylib' -printf '%P (%s bytes)\n'

echo
echo "== substrate shim bundled? =="
find "$APP/Frameworks" -maxdepth 1 -iname '*substrate*' -printf '%P\n'

echo
echo "== main binary loads the tweak? =="
ipsw macho info "$APP/$EXE" 2>/dev/null | grep -iE 'LC_LOAD(_WEAK)?_DYLIB.*(Claudetok|Substrate)' || echo "NOT FOUND in main binary"

echo
echo "== tweak's substrate dep rewired to @rpath? =="
ipsw macho info "$(find "$APP" -name 'MeowTok.dylib' | head -1)" 2>/dev/null | grep -iE 'substrate'

rm -rf "$T"
