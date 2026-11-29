#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
set -euo pipefail
H="$HOME/work/index/MusicallyCore.objc.h"
echo "== subclasses of AWESettingBaseViewController =="
grep -oE '^@interface [A-Za-z0-9_]+ : AWESettingBaseViewController' "$H" | awk '{print $2}' | sort -u
echo
echo "== VC names containing Setting (likely main) =="
grep -oE '^@interface [A-Za-z0-9_]*[Ss]etting[A-Za-z0-9_]*ViewController' "$H" | awk '{print $2}' | sort -u | grep -iE 'main|modern|mine|me|account|new|home|root|base' || true
echo
echo "== itemModelWithType: signature owners (helpers) =="
grep -rnE '\+?\[AWESettingItem(Model|Factory) ' "$H" | head -8 || true
