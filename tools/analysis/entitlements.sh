#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Prints code-signing entitlements of the main app and every extension.
# Usage: entitlements.sh <path/to/Name.app>
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
APP="$1"

echo "== TikTok (main)"
ipsw macho info --ent "$APP/TikTok" 2>&1 | head -120
for ext in "$APP"/PlugIns/*.appex; do
  exe="$(python3 -I -c 'import plistlib,sys;print(plistlib.load(open(sys.argv[1],"rb"))["CFBundleExecutable"])' "$ext/Info.plist")"
  echo
  echo "== $(basename "$ext")"
  ipsw macho info --ent "$ext/$exe" 2>&1 | grep -E 'application-groups|keychain|aps-environment|associated|group\.' -A3 | head -20
done
