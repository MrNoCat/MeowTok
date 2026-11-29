#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Writes trimmed interface signatures for the Stage-A target classes into docs/.
set -euo pipefail
H="$HOME/work/index/MusicallyCore.objc.h"
OUT=$HOME/Claudetok/docs
EX=$HOME/Claudetok/tools/analysis/extract-class.sh

# settings machinery (full)
bash "$EX" AWESettingBaseViewController AWESettingBaseViewModel AWESettingsBaseViewModel AWESettingSectionModel > "$OUT/_sig-settings.txt" 2>/dev/null || true
echo "settings: $(wc -l < "$OUT/_sig-settings.txt") lines"

# video: AWEAwemeModel is huge -> keep only download-relevant members
{
  echo "==================== AWEAwemeModel (filtered) ====================";
  awk '/^@interface AWEAwemeModel[ :(]/{p=1} p{print} p&&/^@end/{exit}' "$H" \
    | grep -iE '@property|awemeID|video|music|author|shareURL|shareInfo|descript|statistics|downloadAddr|playAddr|aweType|imageAlbum|photoMode' | head -80
  echo; echo "==================== AWEVideoModel ===================="; bash "$EX" AWEVideoModel 2>/dev/null
  echo; echo "==================== AWEURLModel ===================="; bash "$EX" AWEURLModel 2>/dev/null
} > "$OUT/_sig-video.txt"
echo "video: $(wc -l < "$OUT/_sig-video.txt") lines"
