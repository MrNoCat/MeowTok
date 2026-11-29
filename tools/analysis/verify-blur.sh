#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Confirms the shipped dylib contains the Liquid Blur components and still loads.
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
IPA="${1:-$HOME/Claudetok/build/out/MeowTok.ipa}"
bash $HOME/Claudetok/tools/analysis/verify-download.sh "$IPA"
T="$(mktemp -d)"
unzip -q "$IPA" 'Payload/*/Frameworks/MeowTok.dylib' -d "$T"
D="$(find "$T" -name MeowTok.dylib | head -1)"
echo
echo "== component classes in shipped dylib =="
strings -n 6 "$D" | grep -E '^(CLDSurfaceView|CLDSparkChip|CLDRowView|CLDSettingsViewController|CLDDownloadHUD)$' | sort -u
echo
echo "== blur API referenced =="
strings -n 6 "$D" | grep -oE 'UIVisualEffectView|UIBlurEffect|effectWithStyle:' | sort -u
rm -rf "$T"
