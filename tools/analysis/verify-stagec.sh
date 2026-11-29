#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Verifies the Stage C (badges / coloured nicks / owner) symbols are in the IPA's dylib.
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
IPA="${1:-$HOME/Claudetok/build/out/MeowTok.ipa}"
T="$(mktemp -d)"
unzip -q "$IPA" 'Payload/*/Frameworks/MeowTok.dylib' -d "$T"
D="$(find "$T" -name MeowTok.dylib | head -1)"

echo "== dylib bytes =="
stat -c %s "$D"

echo
echo "== Stage C symbols =="
strings -n 4 "$D" | grep -E '^(CLDRegistry|CLDBadgeView|feature\.badges|owner\.uid|badges\.localMap)$' | sort -u

echo
echo "== badge hook targets =="
strings -n 4 "$D" | grep -E 'AWECommentPanelCell|configWithComment:|layoutNameLabel|commentModel|currentUser' | sort -u

rm -rf "$T"
