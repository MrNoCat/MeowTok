#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Verifies the rebuilt IPA carries the download module + Photos usage string.
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
IPA="${1:-$HOME/Claudetok/build/out/MeowTok.ipa}"
T="$(mktemp -d)"
unzip -q "$IPA" -d "$T"
APP="$(find "$T/Payload" -maxdepth 1 -name '*.app' | head -1)"
EXE="$(python3 -I -c 'import plistlib,sys;print(plistlib.load(open(sys.argv[1],"rb"))["CFBundleExecutable"])' "$APP/Info.plist")"

echo "== tweak present & loaded =="
find "$APP" -name 'MeowTok.dylib' -printf '%P (%s bytes)\n'
ipsw macho info "$APP/$EXE" 2>/dev/null | grep -iE 'LC_LOAD(_WEAK)?_DYLIB.*Claudetok' || echo "  NOT LOADED"

echo
echo "== tweak links Photos? =="
ipsw macho info "$(find "$APP" -name 'MeowTok.dylib' | head -1)" 2>/dev/null | grep -i 'Photos' || echo "  (no Photos link)"

echo
echo "== Info.plist photo usage strings =="
python3 -I - "$APP/Info.plist" <<'PY'
import plistlib,sys
p=plistlib.load(open(sys.argv[1],'rb'))
for k in ("CFBundleIdentifier","NSPhotoLibraryAddUsageDescription","NSPhotoLibraryUsageDescription"):
    print(f"{k}: {p.get(k)}")
PY
rm -rf "$T"
