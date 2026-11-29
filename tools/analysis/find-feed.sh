#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
set -euo pipefail
C="$HOME/work/index/objc-classes.txt"
H="$HOME/work/index/MusicallyCore.objc.h"
sec(){ echo; echo "== $1 =="; shift; grep -iE "$1" "$C" | head -"${2:-20}" || true; }

sec "side action bar stack"        '^AWEElementStackView$|^AWEPlayInteraction.*(StackView|ElementView)$|StackView$' 15
sec "play interaction controllers" '^AWE(Play|Feed)Interaction[A-Za-z]*(ViewController|Controller)$|^AWEAwemePlayInteractionViewController$'
sec "feed cells"                   '^AWE(Feed|Aweme)[A-Za-z]*(TableViewCell|Cell)$' 20
sec "share action model/cell"      '^AWE[A-Za-z]*Share[A-Za-z]*(Action|Item|Cell)[A-Za-z]*$' 15

echo; echo "== how feed interaction holds the aweme (model/aweme props) =="
awk '/^@interface AWEAwemePlayInteractionViewController[ :(]/{p=1} p{print} p&&/^@end/{exit}' "$H" \
  | grep -iE '@property.*(AWEAwemeModel|aweme|model)' | head -20 || true
