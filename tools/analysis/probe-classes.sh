#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Probes the class index for the subsystems Claudetok needs to hook.
# Usage: probe-classes.sh [index_dir]
set -euo pipefail
OUT="${1:-$HOME/work/index}"
C="$OUT/objc-classes.txt"

probe() {
  local label="$1"; shift
  echo "## $label"
  grep -iE "$1" "$C" | head -"${2:-15}" || true
  echo "   (total: $(grep -icE "$1" "$C"))"
  echo
}

echo "=== ObjC class probes (from $C) ==="
probe "Settings / root list"        'Setting.*(ViewController|TableView|Cell)$' 20
probe "Feed / player"               '^AWE.*(Feed|Player|VideoCell|Playlet)' 20
probe "Profile"                     '(Profile).*(ViewController|HeaderView|Cell)$' 20
probe "Comments"                    'Comment.*(ViewController|Cell|InputView)$' 20
probe "Avatar"                      'Avatar|HeadImage|AvatarImageView' 20
probe "Region / locale / store"     'Region|StoreRegion|Locale.*Manager|TTRegion' 20
probe "Download / save"             'Download|SaveVideo|DownloadManager|VideoExport' 20
probe "Nickname / username label"   'NicknameLabel|UserNameLabel|NameLabel$' 20
probe "Theme / appearance / color"  '(Theme|Appearance|Skin).*Manager|ColorManager' 20
probe "Networking (region signals)" 'HTTPRequest|NetworkManager|TTNet|RequestModel' 15
