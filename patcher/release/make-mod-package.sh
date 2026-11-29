#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Builds the MeowTok mod package (what Meow Patcher downloads) from the desktop build output.
# It contains only the mod — never TikTok's own binary or assets:
#   mod.json                      {"version", "tiktok", "dylib"}
#   MeowTok.dylib               the tweak (CydiaSubstrate load path already @rpath, as cyan wrote it)
#   Frameworks/CydiaSubstrate.framework   ElleKit 1.1.3 shim bundled by cyan (BSD-style, LICENSE inside)
#   Bundle/                       files added to the .app root; subfolders = replacements only
#   Info-additions.plist          keys merged into the app's Info.plist
#   icon.png                      default MeowTok icon (1024², used if the user keeps "MeowTok icon")
# Usage: bash release/make-mod-package.sh [path/to/MeowTok.ipa] [outdir]
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
IPA="${1:-$ROOT/build/out/MeowTok.ipa}"
OUTDIR="${2:-$HERE/out}"
[ -f "$IPA" ] || { echo "no IPA: $IPA"; exit 1; }

VERSION="$(grep -i '^Version:' "$ROOT/src/control" | awk '{print $2}')"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
unzip -q "$IPA" 'Payload/*.app/Info.plist' 'Payload/*.app/Frameworks/MeowTok.dylib' \
  'Payload/*.app/Frameworks/CydiaSubstrate.framework/*' 'Payload/*.app/cld_*' \
  'Payload/*.app/Launch Screen I18N.storyboardc/*' -d "$T/ipa" || { echo "unzip failed"; exit 1; }
APP="$(ls -d "$T"/ipa/Payload/*.app | head -1)"
TIKTOK="$(python3 -c 'import plistlib,sys; print(plistlib.load(open(sys.argv[1],"rb")).get("CFBundleShortVersionString",""))' "$APP/Info.plist")"

P="$T/pkg"; mkdir -p "$P/Frameworks" "$P/Bundle"
cp "$APP/Frameworks/MeowTok.dylib" "$P/" || exit 1
cp -R "$APP/Frameworks/CydiaSubstrate.framework" "$P/Frameworks/" || exit 1
cp "$APP"/cld_*.png "$P/Bundle/" || exit 1
cp "$APP"/cld_*.ttf "$APP"/cld_*-OFL.txt "$P/Bundle/" 2>/dev/null || true   # 2.1.16: the bundled Nunito and its licence
cp "$APP"/cld_*.jpg "$P/Bundle/" 2>/dev/null || true   # 2.1.20: the «Аварийка» pictures
cp "$ROOT/build/info-additions.plist" "$P/Info-additions.plist"
# Alternate app icons (menu → «Иконка приложения»): merged one level deep into TikTok's
# CFBundleIcons by the patcher (1.0.1+), which keeps the primary icon. A separate file, so an
# older patcher (top-level replace) never sees it and cannot wipe CFBundleIcons.
python3 - "$APP/Info.plist" "$P/Info-merge.plist" <<'PY'
import plistlib, sys
d = plistlib.load(open(sys.argv[1], 'rb'))
out = {}
for key in ('CFBundleIcons', 'CFBundleIcons~ipad'):
    alt = d.get(key, {}).get('CFBundleAlternateIcons')
    if alt: out[key] = {'CFBundleAlternateIcons': alt}
plistlib.dump(out, open(sys.argv[2], 'wb'))
print('alternate icons for the patcher:', ', '.join(out.get('CFBundleIcons', {}).get('CFBundleAlternateIcons', {})))
PY
cp "$ROOT/build/appicon.png" "$P/icon.png"
# 2.1.8: «MeowTok для Safari» — PlugIns/MeowTokSafari.appex (placeholder id com.zhiliaoapp.musically.meowtoksafari: the
# patcher sets <app id>.meowtoksafari and signs it) and the «meowtok» URL scheme it needs (mod.json "urlSchemes", appended
# to TikTok's CFBundleURLTypes). An older patcher ignores both.
# 2.1.21: «meowtok» is also Meow Patcher's way into the mod (meowtok://patcher-login), so it goes in always.
EXTJSON='  "urlSchemes": ["meowtok"],'
if [ -d "$ROOT/build/out/MeowTokSafari.appex" ]; then
  mkdir -p "$P/PlugIns" && cp -R "$ROOT/build/out/MeowTokSafari.appex" "$P/PlugIns/" || exit 1
  # 2.1.11: the extension takes TikTok's version (the app it goes into), as iOS / Safari expect.
  python3 - "$APP/Info.plist" "$P/PlugIns/MeowTokSafari.appex/Info.plist" <<'PY' || exit 1
import plistlib, sys
d = plistlib.load(open(sys.argv[1], 'rb'))
e = plistlib.load(open(sys.argv[2], 'rb'))
for k in ('CFBundleShortVersionString', 'CFBundleVersion'):
    if d.get(k): e[k] = d[k]
plistlib.dump(e, open(sys.argv[2], 'wb'))
print('safari extension version:', e.get('CFBundleShortVersionString'), e.get('CFBundleVersion'))
PY
  EXTJSON='  "plugins": ["PlugIns/MeowTokSafari.appex"],
  "urlSchemes": ["meowtok"],'
fi
# The launch-screen logo is a same-length name swap inside TikTok's own nib, applied by the patcher on
# the device (same 21 bytes repack.sh changes) — so no TikTok file is ever published.
cat > "$P/mod.json" <<EOF
{
  "name": "MeowTok",
  "version": "$VERSION",
  "tiktok": "$TIKTOK",
  "dylib": "MeowTok.dylib",
$EXTJSON
  "patches": [
    {"dir": "Launch Screen I18N.storyboardc", "find": "icon_splash_logo_i18n", "replace": "cld_splash_logo_cloud"}
  ]
}
EOF

mkdir -p "$OUTDIR"
OUT="$OUTDIR/meowtok-mod-$VERSION.zip"
rm -f "$OUT"
(cd "$P" && zip -qry "$OUT" .) || exit 1
echo "package: $OUT"
echo "version: $VERSION  tiktok: $TIKTOK"
sha256sum "$OUT" | awk '{print "sha256: " $1}'
(cd "$P" && find . -type f | sort | sed 's/^/  /')
