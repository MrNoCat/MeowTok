#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# End-to-end test of the patch pipeline on Linux/WSL with the bridge code the iOS app links.
# Uses the real TikTok IPA + the mod package, a throw-away test CA / cert / provisioning profile
# (NOT Apple-issued: proves the signature structure, not that iOS would trust that test cert).
# Usage: bash patcher/tests/run-tests.sh [tiktok.ipa]
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
P="$(cd "$HERE/.." && pwd)"
IPA="${1:-$HOME/work/TikTok_v47.9.0.ipa}"
TKVER="${TKVER:-47.9.0}"   # the version inside that IPA
MODZIP="$(ls -t "$P"/release/out/meowtok-mod-*.zip 2>/dev/null | head -1)"
OTOOL="$HOME/patcher-deps/swift-tc/linux/iphone/bin/otool"
W="${TMPDIR:-/tmp}/meowtok-tests"; rm -rf "$W"; mkdir -p "$W"
[ -f "$IPA" ] || { echo "no TikTok IPA: $IPA"; exit 1; }
[ -n "$MODZIP" ] || { echo "no mod package: run release/make-mod-package.sh"; exit 1; }
fail=0
check() { if eval "$2"; then echo "  ok:   $1"; else echo "  FAIL: $1"; fail=1; fi; }

echo "== build host driver"
Z="$P/vendor/zsign/src"
SRCS="$P/Bridge/ZSignBridge.cpp $(ls "$Z"/*.cpp | grep -v '/zsign.cpp$') $Z/common/*.cpp"
for c in ioapi unzip zip; do
  gcc -O1 -w -c "$Z/third-party/minizip/$c.c" -o "$W/$c.o" || { echo "host build failed"; exit 1; }
done
(cd "$W" && g++ -std=c++17 -O1 -w -I"$P/Bridge" -I"$Z" -I"$Z/common" -I"$Z/third-party/minizip" \
  -c $SRCS "$HERE/patch-test.cpp" "$HERE/p12-test.cpp") || { echo "host build failed"; exit 1; }
LIBOBJ="$(ls "$W"/*.o | grep -v -e '/patch-test.o$' -e '/p12-test.o$')"
g++ $LIBOBJ "$W/patch-test.o" -lcrypto -lz -o "$W/patch-test" || { echo "host link failed"; exit 1; }
g++ $LIBOBJ "$W/p12-test.o" -lcrypto -lz -o "$W/p12-test" || { echo "host link failed"; exit 1; }

echo "== test identity (local CA -> 'Apple Development' leaf, p12, profile)"
(cd "$W" && bash "$HERE/make-test-identity.sh" >/dev/null 2>&1) || { echo "identity failed"; exit 1; }

mkdir -p "$W/mod" && unzip -q "$MODZIP" -d "$W/mod"
python3 -I -c 'from PIL import Image' 2>/dev/null && HAVEPIL=1 || HAVEPIL=0

inspect() {  # $1 out.ipa -> unpacked app in $W/x/Payload/*.app
  rm -rf "$W/x"; mkdir -p "$W/x"; unzip -q "$1" -d "$W/x"; APP="$(ls -d "$W"/x/Payload/*.app | head -1)"
  INFO() { python3 -I -c 'import plistlib,sys; d=plistlib.load(open(sys.argv[1],"rb")); print(d.get(sys.argv[2],""))' "$APP/Info.plist" "$1"; }
  EXE="$APP/$(INFO CFBundleExecutable)"
}

echo "== case 1: cert-signed, keep bundle id, name MeowTok, MeowTok icon"
"$W/patch-test" "$IPA" "$W/mod" "$W/out1.ipa" "$W/work" - MeowTok "$W/mod/icon.png" \
  "$W/test.p12" testpass "$W/test.mobileprovision" | tee "$W/log1" | grep -v '^\[stage\]'
check "patch succeeded" 'grep -q "^OK" "$W/log1"'
check "all 4 stages reported" '[ "$(grep -c "^\[stage\]" "$W/log1")" = 4 ]'
inspect "$W/out1.ipa"
check "bundle id kept (com.zhiliaoapp.musically)" '[ "$(INFO CFBundleIdentifier)" = com.zhiliaoapp.musically ]'
check "display name = MeowTok" '[ "$(INFO CFBundleDisplayName)" = MeowTok ]'
check "Photos usage key merged" '[ -n "$(INFO NSPhotoLibraryAddUsageDescription)" ]'
check "CFBundleIconName dropped (loose icons win)" '! grep -aq CFBundleIconName "$APP/Info.plist"'
check "icon PNG replaced" 'cmp -s "$W/mod/icon.png" "$(ls "$APP"/*AppIcon*60x60@2x.png 2>/dev/null | head -1)"'
check "dylib in Frameworks" '[ -f "$APP/Frameworks/MeowTok.dylib" ]'
check "CydiaSubstrate.framework" '[ -f "$APP/Frameworks/CydiaSubstrate.framework/CydiaSubstrate" ]'
check "package ships no TikTok file" '! (cd "$W/mod" && find . -name "*.nib" -o -name "*.car" -o -iname "TikTok*" | grep -q .)'
check "brand PNGs at app root" '[ -f "$APP/cld_splash_logo_cloud@3x.png" ]'
check "launch nib patched on device = repack.sh nib" 'cmp -s "$P/../build/launch/01J-lp-oVM-view-Ze5-6b-2t3.nib" "$APP/Launch Screen I18N.storyboardc/01J-lp-oVM-view-Ze5-6b-2t3.nib"'
check "LC_LOAD_WEAK_DYLIB @rpath/MeowTok.dylib" '"$OTOOL" -l "$EXE" | grep -B2 "@rpath/MeowTok.dylib" | grep -q LC_LOAD_WEAK_DYLIB'
check "injected exactly once" '[ "$("$OTOOL" -l "$EXE" | grep -c "@rpath/MeowTok.dylib")" = 1 ]'
check "rpath has @executable_path/Frameworks" '"$OTOOL" -l "$EXE" | grep -A2 LC_RPATH | grep -q "@executable_path/Frameworks"'
check "extensions stripped" '[ ! -d "$APP/PlugIns" ] && [ ! -d "$APP/Extensions" ]'
ZIPINFO() { python3 -I - "$1" <<'PY'
import stat, sys, zipfile
z = zipfile.ZipFile(sys.argv[1]); il = z.infolist()
exe = [i for i in il if i.filename.count("/") == 2 and not i.filename.endswith("/") and (i.external_attr >> 16) & 0o111]
print("first=%s unix=%d exec=%d stored=%d deflated=%d" % (il[0].filename, all(i.create_system == 3 for i in il),
      len(exe), sum(i.compress_type == 0 for i in il), sum(i.compress_type == 8 for i in il)))
PY
}
ZI1="$(ZIPINFO "$W/out1.ipa")"; echo "  zip: $ZI1"
check "packer: Payload/ first, made by Unix" 'grep -q "first=Payload/ unix=1" <<<"$ZI1"'
check "packer: executable bit kept" '! grep -q "exec=0 " <<<"$ZI1"'
check "packer: byte progress reported to the end" 'grep -q "^\[progress\] 3 " "$W/log1"'
check "embedded.mobileprovision" 'cmp -s "$W/test.mobileprovision" "$APP/embedded.mobileprovision"'
check "entitlements from profile" 'strings "$EXE" | grep -q "TESTTEAM01.com.zhiliaoapp.musically"'
python3 -I "$HERE/verify_signature.py" "$APP" --cms | sed 's/^/  /'; [ "${PIPESTATUS[0]}" = 0 ] || fail=1
check "cert: every Mach-O signed, DER entitlements covered" 'python3 -I "$HERE/cs_ents.py" --app "$APP"'

echo "== case 2: re-patch an already patched IPA (idempotent), custom bundle id + name, ad-hoc"
"$W/patch-test" "$W/out1.ipa" "$W/mod" "$W/out2.ipa" "$W/work" com.example.meowtok "Мой Скай" - | tee "$W/log2" | grep -v '^\[stage\]'
check "patch succeeded" 'grep -q "^OK" "$W/log2"'
inspect "$W/out2.ipa"
check "bundle id changed" '[ "$(INFO CFBundleIdentifier)" = com.example.meowtok ]'
check "unicode display name" '[ "$(INFO CFBundleDisplayName)" = "Мой Скай" ]'
check "still injected exactly once" '[ "$("$OTOOL" -l "$EXE" | grep -c "@rpath/MeowTok.dylib")" = 1 ]'
check "no profile in ad-hoc build" '[ ! -f "$APP/embedded.mobileprovision" ]'
# 1.2.3: the mod's Safari extension and its URL scheme are in every ad-hoc build, TikTok's extensions are not.
if grep -q '"plugins"' "$W/mod/mod.json"; then
  check "mod extension kept, TikTok's gone" '[ "$(ls "$APP/PlugIns")" = MeowTokSafari.appex ]'
  check "extension id = <app id>.meowtoksafari" '[ "$(python3 -I -c "import plistlib,sys; print(plistlib.load(open(sys.argv[1],\"rb\"))[\"CFBundleIdentifier\"])" "$APP/PlugIns/MeowTokSafari.appex/Info.plist")" = com.example.meowtok.meowtoksafari ]'
  check "meowtok URL scheme added once" '[ "$(python3 -I -c "import plistlib,sys; print(sum(\"meowtok\" in t.get(\"CFBundleURLSchemes\",[]) for t in plistlib.load(open(sys.argv[1],\"rb\"))[\"CFBundleURLTypes\"]))" "$APP/Info.plist")" = 1 ]'
  check "extension signed" '[ -f "$APP/PlugIns/MeowTokSafari.appex/_CodeSignature/CodeResources" ]'
fi
python3 -I "$HERE/verify_signature.py" "$APP" | sed 's/^/  /'; [ "${PIPESTATUS[0]}" = 0 ] || fail=1

echo "== case 2b: IPA version read without unpacking (shown after import)"
"$W/patch-test" --info "$IPA" > "$W/log2b"
check "original TikTok: bundle + version" "grep -q '^info rc=0 bundle=com.zhiliaoapp.musically version=$TKVER\$' '$W/log2b'"
"$W/patch-test" --info "$W/out2.ipa" > "$W/log2c"
check "patched IPA: own bundle id" "grep -q '^info rc=0 bundle=com.example.meowtok version=$TKVER\$' '$W/log2c'"
check "not a zip -> rc=-1" '! "$W/patch-test" --info "$W/log2b" | grep -q "rc=0"'

echo "== case 2c: export with widgets and share extension kept (ad-hoc)"
TICKET=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
KEEP_EXT=1 ZIP_LEVEL=0 DISPLAY_VERSION=2.3.0 UPDATE_NAME="Epic Style Update" BETA_TICKET=$TICKET "$W/patch-test" "$IPA" "$W/mod" "$W/out3.ipa" "$W/work" - MeowTok - | tee "$W/log2d" | grep -v '^\[stage\]'
check "patch succeeded" 'grep -q "^OK" "$W/log2d"'
check "unpacked app only renamed, deleted in background (no wait at 100%)" 'grep -q "^\[cleanup\] renamed" "$W/log2d"'
check "after 100%: entries, zip closed, app moved aside reported in order" '[ "$(grep -o "^\[progress\] [456] " "$W/log2d" | tr -d "\n")" = "[progress] 4 [progress] 5 [progress] 6 " ]'
inspect "$W/out3.ipa"
check "Info.plist MeowTokDisplayVersion = 2.3.0 (release version set by the owner)" '[ "$(INFO MeowTokDisplayVersion)" = 2.3.0 ]'
check "Info.plist MeowTokUpdateName = Epic Style Update" '[ "$(INFO MeowTokUpdateName)" = "Epic Style Update" ]'
check "Info.plist MeowTokBetaTicket = token hash (beta build)" '[ "$(INFO MeowTokBetaTicket)" = "$TICKET" ]'
inspect "$W/out1.ipa"
check "no MeowTokBetaTicket in a build without one" '[ -z "$(INFO MeowTokBetaTicket)" ]'
inspect "$W/out3.ipa"
# 1.2.0 (owner's Dopamine crash: MusicallyCore «code signature invalid»): like ldid -e/-S, a binary without its own
# entitlements gets none in the ad-hoc signature (and no ALLOW_UNSIGNED); the app keeps its own.
ENTS() { python3 -I "$HERE/cs_ents.py" "$1"; }
check "ad-hoc: MusicallyCore has no entitlements blob, execseg flags 0 (like ldid -S)" '[ "$(ENTS "$APP/Frameworks/MusicallyCore.framework/MusicallyCore")" = "ents=none execseg=0x0 der=none" ]'
check "ad-hoc: mod dylib keeps its own entitlements, DER slot 7 hashed" 'ENTS "$APP/Frameworks/MeowTok.dylib" | grep -q "der=ok$"'
check "ad-hoc: every Mach-O signed, DER entitlements covered by the CodeDirectory" 'python3 -I "$HERE/cs_ents.py" --app "$APP"'
check "ad-hoc: app executable keeps its own entitlements" 'ENTS "$EXE" | grep -q "application-identifier"'
SHX="$APP/PlugIns/AwemeShareExtension.appex"; SHX="$SHX/$(python3 -I -c 'import plistlib,sys; print(plistlib.load(open(sys.argv[1],"rb"))["CFBundleExecutable"])' "$SHX/Info.plist")"
check "ad-hoc: share extension keeps its own entitlements" 'ENTS "$SHX" | grep -q "application-identifier"'
check "share extension kept" '[ -d "$APP/PlugIns/AwemeShareExtension.appex" ]'
check "widget extension kept" '[ -d "$APP/PlugIns/AwemeWidgetExtension.appex" ]'
check "watch app still removed" '[ ! -d "$APP/Watch" ]'
ZI3="$(ZIPINFO "$W/out3.ipa")"; echo "  zip: $ZI3"
check "level 0 (install): everything stored" 'grep -q " deflated=0$" <<<"$ZI3"'
python3 -I "$HERE/verify_signature.py" "$APP" | sed 's/^/  /'; [ "${PIPESTATUS[0]}" = 0 ] || fail=1

echo "== case 3: error paths"
"$W/patch-test" "$IPA" "$W/mod" "$W/o.ipa" "$W/work" - - - "$W/test.p12" WRONG "$W/test.mobileprovision" > "$W/log3"
check "wrong p12 password -> clear error" 'grep -q "FAILED: Не удалось загрузить сертификат" "$W/log3"'
printf 'not a zip' > "$W/bad.ipa"
"$W/patch-test" "$W/bad.ipa" "$W/mod" "$W/o.ipa" "$W/work" - - - > "$W/log4"
check "garbage IPA -> clear error" 'grep -q "FAILED: Не удалось распаковать" "$W/log4"'
mkdir -p "$W/emptymod"
"$W/patch-test" "$IPA" "$W/emptymod" "$W/o.ipa" "$W/work" - - - > "$W/log5"
check "broken mod package -> clear error" 'grep -q "FAILED: Пакет мода повреждён" "$W/log5"'
# Encrypted binary: flip cryptid of a copy of the real executable.
rm -rf "$W/enc" && mkdir -p "$W/enc" && cp -R "$W/x/Payload" "$W/enc/" && APPE="$(ls -d "$W"/enc/Payload/*.app)"
python3 -I - "$APPE" <<'EOF'
import plistlib, struct, sys
app = sys.argv[1]
exe = app + "/" + plistlib.load(open(app + "/Info.plist", "rb"))["CFBundleExecutable"]
d = bytearray(open(exe, "rb").read())
n, p, done = struct.unpack_from("<I", d, 16)[0], 32, False
for _ in range(n):
    cmd, size = struct.unpack_from("<II", d, p)
    if cmd == 0x2C:
        struct.pack_into("<I", d, p + 16, 1); done = True
    p += size
if not done:  # no LC_ENCRYPTION_INFO_64 present in this build: nothing to flip
    sys.exit(3)
open(exe, "wb").write(d)
EOF
rc=$?
if [ $rc = 0 ]; then
  (cd "$W/enc" && zip -qry ../enc.ipa Payload)
  "$W/patch-test" "$W/enc.ipa" "$W/mod" "$W/o.ipa" "$W/work" - - - > "$W/log6"
  check "encrypted IPA -> clear error" 'grep -q "FAILED: IPA зашифрован" "$W/log6"'
else
  echo "  skip: binary has no LC_ENCRYPTION_INFO_64 to flip"
fi
echo "== case 4: the signature checker itself catches tampering"
inspect "$W/out1.ipa"
printf 'x' >> "$APP/cld_logo@2x.png"
check "tampered resource detected" '! python3 -I "$HERE/verify_signature.py" "$APP" >/dev/null'
inspect "$W/out1.ipa"
printf '\x01' | dd of="$EXE" bs=1 seek=40000 conv=notrunc 2>/dev/null
check "tampered code page detected" '! python3 -I "$HERE/verify_signature.py" "$APP" >/dev/null'
echo "== case 5: .p12 import (OpenSSL parser used instead of SecPKCS12Import)"
(
  cd "$W"
  openssl pkcs12 -export -inkey leaf.key -in leaf.pem -passout pass:pw -out aes.p12            # OpenSSL 3: AES-256 + PBKDF2
  openssl pkcs12 -export -legacy -inkey leaf.key -in leaf.pem -passout pass:pw -out legacy.p12 # RC2-40 / 3DES (Keychain style)
  openssl pkcs12 -export -inkey leaf.key -in leaf.pem -passout pass: -out nopass.p12           # empty password
  openssl pkcs12 -export -nokeys -in leaf.pem -passout pass:pw -out nokey.p12                 # certificate only
) >/dev/null 2>&1
DERLEN="$(openssl x509 -in "$W/leaf.pem" -outform DER | wc -c)"
p12() { "$W/p12-test" "$W/$1" "$2"; }
check "AES p12 (OpenSSL 3 default) opens" 'p12 aes.p12 pw | grep -q "^rc=0 cn=Apple Development: MeowTok Test (TESTTEAM01) der=$DERLEN$"'
check "legacy RC2/3DES p12 opens" 'p12 legacy.p12 pw | grep -q "^rc=0 "'
check "password-less p12 opens with empty field" 'p12 nopass.p12 - | grep -q "^rc=0 "'
check "test.p12 from the identity opens" 'p12 test.p12 testpass | grep -q "^rc=0 "'
check "wrong password -> -2" 'p12 aes.p12 nope | grep -q "^rc=-2 "'
check "certificate without key -> -3" 'p12 nokey.p12 pw | grep -q "^rc=-3 "'
check "not a p12 -> -1" 'p12 bad.ipa pw | grep -q "^rc=-1 "'
check "work folder cleaned up" '[ ! -d "$W/work/payload" ]'

echo
[ $fail = 0 ] && echo "ALL TESTS PASSED" || echo "SOME TESTS FAILED"
exit $fail
