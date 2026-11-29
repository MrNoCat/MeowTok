#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
set -euo pipefail
H="$HOME/work/index/MusicallyCore.objc.h"
for cls in AWEFeedViewCell AWEAwemeDetailTableViewCell; do
  echo "== $cls : aweme/model members =="
  awk -v c="$cls" '$0 ~ "^@interface "c"[ :(]"{p=1} p{print} p&&/^@end/{exit}' "$H" \
    | grep -iE '@"AWEAwemeModel"|aweme|@property.*model' | head -20 || true
  echo
done
echo "== AWEAwemeModel awemeID member =="
awk '/^@interface AWEAwemeModel[ :(]/{p=1} p{print} p&&/^@end/{exit}' "$H" | grep -iE 'awemeID' | head -5 || true
