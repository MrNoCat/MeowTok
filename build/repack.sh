#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Injects the compiled Claudetok tweak into the TikTok IPA and rebundles it.
# Keeps the original bundle id com.zhiliaoapp.musically so TikTok's keychain
# access group suffix still matches after re-signing and the session persists
# (login/feed/profile work). Consequence: it REPLACES the stock TikTok — two
# apps cannot share one bundle id. Display name/icon stay "Claudetok" (cosmetic,
# like another mod's own name over the same id).
#
# Run (Linux / distrobox meowtok):  bash $HOME/Claudetok/build/repack.sh "$HOME/work/TikTok_v47.9.0.ipa"
#
# cyan bundles an ElleKit/CydiaSubstrate shim so the tweak's hooks work on a
# non-jailbroken (sideloaded) install, and rewrites the CydiaSubstrate load path.
#   -b  new bundle id   -n new name   -e strip all extensions (free-cert friendly)
#   -q  thin to arm64   -c 9 strongest compression (the IPA is ~99% TikTok's own binary)
# Add -s only for the TrollStore/AppSync path (SideStore/AltStore re-sign themselves).
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"

IPA="${1:?usage: repack.sh <input.ipa> [--trollstore]}"
TROLL="${2:-}"
HERE="$(cd "$(dirname "$0")" && pwd)"
DYLIB="$HERE/../src/.theos/obj/arm64/MeowTok.dylib"
OUT="$HERE/out"; mkdir -p "$OUT"

[ -f "$DYLIB" ] || { echo "build the tweak first: bash build/build.sh"; exit 1; }

# Pre-validate input IPA archive against symlinks, Zip Slip, and Zip Bomb before invoking cyan/unzip.
python3 - "$IPA" <<'PY'
import stat, sys, zipfile
ipa = sys.argv[1]
max_files, max_total = 65536, 4 * 1024 * 1024 * 1024
total, comp_total = 0, 0
with zipfile.ZipFile(ipa, "r") as zf:
    infos = zf.infolist()
    if len(infos) > max_files:
        sys.exit("ERROR: IPA has too many entries")
    for info in infos:
        mode = (info.external_attr >> 16) & 0xFFFF
        if stat.S_ISLNK(mode):
            sys.exit(f"ERROR: IPA contains symlink entry: {info.filename}")
        fn = info.filename
        if not fn or "\x00" in fn or "\\" in fn or fn.startswith("/"):
            sys.exit(f"ERROR: Unsafe IPA path: {fn!r}")
        parts = [p for p in fn.split("/") if p]
        if any(p in (".", "..") or ":" in p for p in parts):
            sys.exit(f"ERROR: Unsafe IPA path: {fn!r}")
        total += info.file_size
        eff_comp = max(1, info.compress_size) if info.compress_type != zipfile.ZIP_STORED else info.compress_size
        comp_total += max(1, info.compress_size)
        if total > max_total or (eff_comp > 0 and info.file_size > 16 * 1024 * 1024 and info.file_size / eff_comp > 100):
            sys.exit(f"ERROR: Suspicious uncompressed size/ratio in IPA: {fn}")
    if total > 64 * 1024 * 1024 and total / max(1, comp_total) > 100:
        sys.exit("ERROR: Suspicious aggregate compression ratio in IPA")
PY

ARGS=( -i "$IPA" -o "$OUT/MeowTok.ipa" -f "$DYLIB"
       -b com.zhiliaoapp.musically -n meowtok -m 15.0 -e -q -c 9
       -l "$HERE/info-additions.plist" --overwrite )
[ -f "$HERE/appicon.png" ] && ARGS+=( -k "$HERE/appicon.png" )   # custom Claudetok icon
[ "$TROLL" = "--trollstore" ] && ARGS+=( -s )

echo "cyan ${ARGS[*]}"
cyan "${ARGS[@]}"

# Brand assets: loose logo PNGs + launch nib patched to name cld_splash_logo_cloud,
# alternate icons.
# Added after cyan; ESign/SideStore re-sign the whole bundle anyway.
# Helper to safely extract and validate Payload/<App>.app (blocks zip path traversal)
safe_appdir() {
  local d
  d="$(unzip -Z1 "$1" | awk -F/ '$1 == "Payload" && $2 ~ /\.app$/ && !d {d=$1"/"$2} END{print d}')"
  if [[ ! "$d" =~ ^Payload/[A-Za-z0-9._\ -]+\.app$ ]] || [[ "$d" == *..* ]]; then
    echo "ERROR: invalid APPDIR in IPA: $d" >&2
    exit 1
  fi
  printf '%s' "$d"
}

if [ -d "$HERE/launch" ] || [ -d "$HERE/icons" ] || [ -f "$HERE/appicon.png" ]; then
  APPDIR="$(safe_appdir "$OUT/MeowTok.ipa")"
  STAGE=$(mktemp -d)
  trap 'rm -rf "$STAGE"' EXIT
  mkdir -p "$STAGE/$APPDIR"
  if [ -d "$HERE/launch" ]; then
    mkdir -p "$STAGE/$APPDIR/Launch Screen I18N.storyboardc"
    cp "$HERE/launch/"*.png "$STAGE/$APPDIR/" 2>/dev/null || true
    cp "$HERE/launch/"cld_*.ttf "$HERE/launch/"cld_*-OFL.txt "$STAGE/$APPDIR/" 2>/dev/null || true   # 2.1.16: Nunito (SIL OFL 1.1), the default font
    cp "$HERE/launch/"cld_*.jpg "$STAGE/$APPDIR/" 2>/dev/null || true   # 2.1.20: the owner's «Аварийка» pictures
    cp "$HERE/launch/"*.nib "$STAGE/$APPDIR/Launch Screen I18N.storyboardc/" 2>/dev/null || true
  fi
  if [ ! -f "$STAGE/$APPDIR/cld_logo.png" ] && [ -f "$HERE/appicon.png" ]; then
    python3 - "$HERE/appicon.png" "$STAGE/$APPDIR/cld_logo.png" <<'PY' 2>/dev/null || true
from PIL import Image
import sys
Image.open(sys.argv[1]).convert('RGB').resize((180, 180), Image.LANCZOS).save(sys.argv[2])
PY
  fi
  # Alternate app icons (menu → «Иконка приложения»): loose PNGs + CFBundleAlternateIcons,
  # merged into the existing CFBundleIcons so the primary icon stays as cyan set it.
  if [ -d "$HERE/icons" ]; then
    cp "$HERE/icons/"*.png "$STAGE/$APPDIR/"
    unzip -p "$OUT/MeowTok.ipa" "$APPDIR/Info.plist" > "$STAGE/Info.orig.plist"
    python3 - "$STAGE/Info.orig.plist" "$STAGE/$APPDIR/Info.plist" "$HERE/icons" <<'EOF'
import plistlib, sys, os, re
src, dst, icons = sys.argv[1:4]
d = plistlib.load(open(src, 'rb'))
names = sorted({re.sub(r'@[23]x\.png$', '', f) for f in os.listdir(icons) if f.endswith('.png')})
alt = {n.replace('cld_icon_', ''): {'CFBundleIconFiles': [n], 'UIPrerenderedIcon': True} for n in names}
for key in ('CFBundleIcons', 'CFBundleIcons~ipad'):
    d.setdefault(key, {})['CFBundleAlternateIcons'] = alt
plistlib.dump(d, open(dst, 'wb'), fmt=plistlib.FMT_BINARY)
print('alternate icons:', ', '.join(alt))
EOF
    rm -f "$STAGE/Info.orig.plist"
  fi
  (cd "$STAGE" && zip -q -r "$OUT/MeowTok.ipa" Payload)
  rm -rf "$STAGE"
  echo "brand assets -> $APPDIR"
fi
# 2.1.8: «MeowTok для Safari» (build/build-safari-ext.sh → build/out/MeowTokSafari.appex) goes into PlugIns with the id
# <app id>.meowtoksafari, and the app gets the «meowtok» URL scheme the extension opens (appended to TikTok's own
# CFBundleURLTypes, which stay as they are).
EXT="$OUT/MeowTokSafari.appex"
if [ -d "$EXT" ]; then
  APPDIR="$(safe_appdir "$OUT/MeowTok.ipa")"
  STAGE=$(mktemp -d)
  trap 'rm -rf "$STAGE"' EXIT
  mkdir -p "$STAGE/$APPDIR/PlugIns"
  cp -R "$EXT" "$STAGE/$APPDIR/PlugIns/"
  unzip -p "$OUT/MeowTok.ipa" "$APPDIR/Info.plist" > "$STAGE/Info.orig.plist"
  python3 - "$STAGE/Info.orig.plist" "$STAGE/$APPDIR/Info.plist" "$STAGE/$APPDIR/PlugIns/MeowTokSafari.appex/Info.plist" <<'PY'
import plistlib, sys
src, dst, ext = sys.argv[1:4]
d = plistlib.load(open(src, 'rb'))
types = d.setdefault('CFBundleURLTypes', [])
if not any('meowtok' in (t.get('CFBundleURLSchemes') or []) for t in types):
    types.append({'CFBundleURLName': 'meowtok', 'CFBundleURLSchemes': ['meowtok']})
plistlib.dump(d, open(dst, 'wb'), fmt=plistlib.FMT_BINARY)
e = plistlib.load(open(ext, 'rb'))
e['CFBundleIdentifier'] = d['CFBundleIdentifier'] + '.meowtoksafari'
# 2.1.11: an extension carries its app's version (iOS / Safari expect the two to match).
for k in ('CFBundleShortVersionString', 'CFBundleVersion'):
    if d.get(k): e[k] = d[k]
plistlib.dump(e, open(ext, 'wb'))
print('safari extension:', e['CFBundleIdentifier'], '| meowtok:// scheme added')
PY
  rm -f "$STAGE/Info.orig.plist"
  (cd "$STAGE" && zip -q -r "$OUT/MeowTok.ipa" Payload)
  rm -rf "$STAGE"
fi
# TikTok ships 62 language packs (Languages/*.zip); only English (the base, en.awelocdata)
# and the ones in KEEP_LANGS are kept. Override: KEEP_LANGS="ru-RU uk-UA" bash repack.sh …
KEEP_LANGS="${KEEP_LANGS:-ru-RU uk-UA be-BY}"
APPDIR="$(safe_appdir "$OUT/MeowTok.ipa")"
DROP=$(unzip -Z1 "$OUT/MeowTok.ipa" | grep -F "$APPDIR/Languages/" | grep '\.zip$' \
       | grep -v -E "/Languages/($(echo "$KEEP_LANGS en" | tr ' ' '|'))(\.zip|-)" || true)
if [ -n "$DROP" ]; then
  printf '%s\n' "$DROP" | tr '\n' '\0' | xargs -0 -r zip -q -d "$OUT/MeowTok.ipa" --
  echo "language packs dropped: $(echo "$DROP" | wc -l) (kept: en $KEEP_LANGS)"
fi
# The file to hand out. Sideload: MeowTok_<version>.ipa (a hard link to MeowTok.ipa, the name
# the verify/release scripts use). TrollStore: MeowTok-TrollStore_<version>.ipa — fakesigned, so
# TrollStore keeps TikTok's ORIGINAL entitlements (associated-domains → tiktok.com links open in
# MeowTok, aps-environment → push, original keychain groups → native login) which a re-sign strips.
VER=$(grep -i '^Version:' "$HERE/../src/control" | awk '{print $2}')
# TrollStore 2.0.9 workaround applied ONLY for --trollstore builds so regular sideload IPAs
# never receive get-task-allow on dylibs/frameworks.
if [ "$TROLL" = "--trollstore" ]; then
  echo "trollstore: giving entitlement-less binaries a minimal blob (TrollStore 2.0.9 workaround)"
  ES=$(mktemp -d); MINENT="$ES/min.plist"
  trap 'rm -rf "$ES"' EXIT
  cat > "$MINENT" <<'PL'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>get-task-allow</key><true/></dict></plist>
PL
  ( cd "$ES" && unzip -q "$OUT/MeowTok.ipa" )
  APP2="$(find "$ES/Payload" -maxdepth 1 -name '*.app' | head -1)"
  CHANGED=0
  while IFS= read -r b; do
    magic="$(od -An -tx1 -N4 "$b" 2>/dev/null | tr -d ' \n')"
    [ "$magic" = "cffaedfe" ] || continue                          # Mach-O 64-bit little-endian (arm64) only
    ldid -e "$b" 2>/dev/null | grep -q '<key>' && continue         # already has entitlements
    ldid -S"$MINENT" "$b" 2>/dev/null && CHANGED=$((CHANGED+1))
  done < <(find "$APP2" -type f)
  echo "trollstore: signed $CHANGED entitlement-less binaries"
  ( cd "$ES" && rm -f "$OUT/MeowTok.ipa" && zip -q -r -y -X -9 "$OUT/MeowTok.ipa" Payload )
  rm -rf "$ES"
  trap - EXIT
fi
if [ "$TROLL" = "--trollstore" ]; then
  rm -f "$OUT"/MeowTok-TrollStore_*.ipa
  mv "$OUT/MeowTok.ipa" "$OUT/MeowTok-TrollStore_$VER.ipa"
  echo "--- result (TrollStore) ---"
  ls -la "$OUT/MeowTok-TrollStore_$VER.ipa"
else
  rm -f "$OUT"/MeowTok_*.ipa
  ln -f "$OUT/MeowTok.ipa" "$OUT/MeowTok_$VER.ipa" 2>/dev/null || cp "$OUT/MeowTok.ipa" "$OUT/MeowTok_$VER.ipa"
  echo "--- result ---"
  ls -la "$OUT/MeowTok_$VER.ipa"
fi
