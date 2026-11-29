#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
IPA="${1:-$HOME/Claudetok/build/out/MeowTok.ipa}"
T="$(mktemp -d)"
unzip -q "$IPA" -d "$T"
APP="$(find "$T/Payload" -maxdepth 1 -name '*.app' | head -1)"
EXE="$(python3 -I -c 'import plistlib,sys;print(plistlib.load(open(sys.argv[1],"rb"))["CFBundleExecutable"])' "$APP/Info.plist")"

echo "== main stub ($EXE) LC_LOAD_DYLIB =="
ipsw macho info "$APP/$EXE" 2>/dev/null | grep -E 'LC_LOAD|LC_RPATH' || true

echo
echo "== grep Claudetok across main + MusicallyCore =="
for b in "$APP/$EXE" "$APP/Frameworks/MusicallyCore.framework/MusicallyCore"; do
  echo "-- $(basename "$b")"
  ipsw macho info "$b" 2>/dev/null | grep -i 'claudetok' || echo "   (no Claudetok ref)"
done

rm -rf "$T"
