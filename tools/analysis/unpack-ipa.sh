#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Unpacks an IPA into an isolated analysis directory inside WSL.
# Static only: nothing from the IPA is ever executed.
# Usage: unpack-ipa.sh <path/to/app.ipa> [out_dir]
set -euo pipefail

IPA="$1"
OUT="${2:-$HOME/work/ipa}"

rm -rf "$OUT"
mkdir -p "$OUT"
unzip -q "$IPA" -d "$OUT/extracted"

APP="$(find "$OUT/extracted/Payload" -maxdepth 1 -name '*.app' -type d | head -1)"
echo "APP=$APP"
du -sh "$APP"
ls "$OUT/extracted"
