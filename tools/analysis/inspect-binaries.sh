#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Checks FairPlay encryption, load commands and signs of third-party injection in an unpacked app.
# Static only. Usage: inspect-binaries.sh <path/to/Name.app>
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
APP="$1"

macho_summary() {
  local bin="$1"
  echo "---- $(basename "$bin")"
  file -b "$bin" | cut -c1-120
  # cryptid 0 = decrypted, 1 = still FairPlay-encrypted
  ipsw macho info "$bin" 2>/dev/null | grep -iE 'LC_ENCRYPTION|cryptid|crypt' | head -3 || true
  ipsw macho info "$bin" 2>/dev/null | grep -E 'LC_(LOAD|LOAD_WEAK|REEXPORT)_DYLIB' \
    | grep -vE '/System/Library/|/usr/lib/' || true
}

echo "== Main executable"
macho_summary "$APP/$(python3 -I -c 'import plistlib,sys;print(plistlib.load(open(sys.argv[1],"rb"))["CFBundleExecutable"])' "$APP/Info.plist")"

echo
echo "== Frameworks"
for fw in "$APP"/Frameworks/*.framework; do
  name="$(basename "$fw" .framework)"
  bid="$(python3 -I -c 'import plistlib,sys;print(plistlib.load(open(sys.argv[1],"rb")).get("CFBundleIdentifier"))' "$fw/Info.plist" 2>/dev/null || echo '?')"
  echo "## $name  ($bid)"
  macho_summary "$fw/$name"
done

echo
echo "== Loose dylibs anywhere in bundle"
find "$APP" -name '*.dylib' -printf '%P  %s bytes\n' | head -20

echo
echo "== Repacker / injection markers"
grep -rIl --exclude-dir=Assets.car -iE 'appassassin|cydiasubstrate|ellekit|libhooker|substitute' "$APP" 2>/dev/null | head -10 || true
for f in "$APP"/Frameworks/*/* "$APP/TikTok"; do
  [[ -f "$f" ]] || continue
  if strings -n 8 "$f" 2>/dev/null | grep -qiE 'appassassin|MSHookMessageEx|ellekit|substrate'; then
    echo "marker in: ${f#$APP/}"
  fi
done
echo "done"
