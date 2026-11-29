#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Prints the @interface..@end block for each class name given.
# Usage: extract-class.sh ClassName [ClassName ...]
set -euo pipefail
H="${INDEX:-$HOME/work/index}/MusicallyCore.objc.h"
for name in "$@"; do
  echo "==================== $name ===================="
  awk -v c="$name" '
    $0 ~ "^@interface "c"[ :(]" {p=1}
    p{print}
    p && $0 ~ /^@end/ {p=0; exit}
  ' "$H"
  echo
done
