#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Compiles the Claudetok tweak to an arm64 dylib (+ .deb) with Theos.
# Run (Linux / distrobox meowtok): bash $HOME/Claudetok/build/build.sh
set -euo pipefail
export THEOS="$HOME/theos"
SRC="$(cd "$(dirname "$0")/../src" && pwd)"
cd "$SRC"

make clean >/dev/null 2>&1 || true
make FINALPACKAGE=1 "$@" 2>&1 | tail -25

echo "--- artifacts ---"
find "$SRC/.theos/obj" -name '*.dylib' -exec sh -c 'echo "$1"; file "$1"' _ {} \;
find "$SRC/packages" -name '*.deb' 2>/dev/null -exec ls -la {} \; || true
