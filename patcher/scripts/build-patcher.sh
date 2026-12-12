#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Builds Meow Patcher IPA on Linux: bash $HOME/Claudetok/patcher/scripts/build-patcher.sh
# Output: patcher/packages/com.m3owmeres.meowpatcher_<ver>.ipa (ldid-signed placeholder; re-sign it with
# SideStore/AltStore/eSign to install). Needs scripts/setup-toolchain.sh to have run once.
set -u
export THEOS="${THEOS:-$HOME/theos}"
# Theos builds its swift-support helper with the host `swift` (SwiftPM) from the same toolchain.
export PATH="$HOME/patcher-deps/swift-tc/linux/iphone/bin:$PATH"
HERE="$(cd "$(dirname "$0")/.." && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
cd "$HERE" || exit 1

if [ ! -f Resources/AppIcon60x60@2x.png ]; then
  PY=""
  for p in python3 "$HOME/.local/share/pipx/venvs/cyan/bin/python"; do
    if "$p" -c "import PIL" >/dev/null 2>&1; then PY="$p"; break; fi
  done
  [ -n "$PY" ] || { echo "Pillow not found (pip install pillow, or use cyan's venv)"; exit 1; }
  "$PY" scripts/make-icons.py "$ROOT" || exit 1
fi

make clean >/dev/null 2>&1
make package FINALPACKAGE=1 > build.log 2>&1
rc=$?
grep -E 'error:|warning: unre|Undefined symbols|ld: ' build.log | head -40
tail -5 build.log
[ $rc -eq 0 ] || { echo "BUILD FAILED (full log: patcher/build.log)"; exit $rc; }
ls -la packages/*.ipa
