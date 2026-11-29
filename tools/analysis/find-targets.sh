#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
set -euo pipefail
C="$HOME/work/index/objc-classes.txt"
sec(){ echo; echo "== $1 =="; shift; grep -iE "$1" "$C" | head -"${2:-25}" || true; }

sec "settings view controllers / models"     '^AWESettings?(Base)?(ViewController|ViewModel|Manager)$'
sec "setting item & section models"           '^AWESetting(Item|Section|Base)[A-Za-z]*(Model)?$'
sec "setting cells"                           '^AWESetting[A-Za-z]*Cell$' 12
sec "the 'settings' root list"                '^AWESettingsViewModel$|^AWESettingBaseViewModel$|^AWESettingSectionModel$|^AWESettingItemModel$'
sec "aweme model core"                        '^AWEAwemeModel$|^AWEAwemeBaseModel$|^AWEURLModel$|^AWEVideoModel$|^AWEAwemeVideoModel$|^AWEImageAlbumImageModel$'
sec "download / save manager"                 '^AWE[A-Za-z]*(Download|Save)[A-Za-z]*(Manager|Service|Helper)$' 20
sec "share panel"                             '^AWE[A-Za-z]*Share[A-Za-z]*(Panel|ViewModel|Manager|Service|View)$' 20
