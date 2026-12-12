#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# One-time setup on Linux: installs the Theos Swift toolchain (kabiroberai/swift-toolchain-linux,
# the toolchain Theos itself recommends for Linux) and builds a static OpenSSL libcrypto for
# arm64 iOS, which zsign needs. Run: bash $HOME/Claudetok/patcher/scripts/setup-toolchain.sh
set -u
export THEOS="${THEOS:-$HOME/theos}"
DEPS="$HOME/patcher-deps"
mkdir -p "$DEPS"
cd "$DEPS" || exit 1

SWIFT_TC="swift-5.8-ubuntu22.04.tar.xz"
SWIFT_URL="https://github.com/kabiroberai/swift-toolchain-linux/releases/download/v2.3.0/$SWIFT_TC"
SWIFT_DIR="$DEPS/swift-tc/linux/iphone"
rm -rf "$THEOS/toolchain/linux/iphone-swift"  # leftover of an earlier layout attempt

if [ ! -x "$SWIFT_DIR/bin/swiftc" ]; then
  echo "== downloading Swift toolchain"
  if [ ! -f "$SWIFT_TC" ]; then
    curl -fL --retry 3 -o "$SWIFT_TC.part" "$SWIFT_URL" || { echo "download failed"; exit 1; }
    mv -f "$SWIFT_TC.part" "$SWIFT_TC"
  fi
  # The archive holds linux/host + linux/iphone with relative symlinks between them; keep that
  # layout in its own root so the mod's existing toolchain ($THEOS/toolchain/linux/iphone) is untouched.
  rm -rf "$DEPS/swift-tc" && mkdir -p "$DEPS/swift-tc"
  tar -xJf "$SWIFT_TC" -C "$DEPS/swift-tc" || { echo "untar failed"; exit 1; }
fi
"$SWIFT_DIR/bin/swiftc" --version || { echo "swiftc does not run (missing libs?)"; ldd "$SWIFT_DIR/bin/swift-frontend" | grep 'not found'; exit 1; }

OSSL_VER="3.0.15"
OSSL_OUT="$DEPS/openssl-ios"
if [ ! -f "$OSSL_OUT/lib/libcrypto.a" ]; then
  echo "== building OpenSSL $OSSL_VER (libcrypto, arm64 iOS)"
  [ -f "openssl-$OSSL_VER.tar.gz" ] || curl -fL --retry 3 -o "openssl-$OSSL_VER.tar.gz" \
    "https://github.com/openssl/openssl/releases/download/openssl-$OSSL_VER/openssl-$OSSL_VER.tar.gz"
  rm -rf "openssl-$OSSL_VER" && tar -xzf "openssl-$OSSL_VER.tar.gz"
  cd "openssl-$OSSL_VER" || exit 1
  SDK="$THEOS/sdks/iPhoneOS16.5.sdk"
  TC="$SWIFT_DIR/bin"
  export PATH="$TC:$PATH"
  export CC="$TC/clang"
  export AR="$TC/ar" RANLIB="$TC/ranlib"
  export CFLAGS="-target arm64-apple-ios15.0 -isysroot $SDK -O2"
  ./Configure darwin64-arm64-cc no-shared no-tests no-asm no-async no-engine \
    no-ui-console no-dso no-module --prefix="$OSSL_OUT" --openssldir=/var/empty \
    CC="$CC" AR="$AR" RANLIB="$RANLIB" >/dev/null || { echo "Configure failed"; exit 1; }
  # darwin64-arm64-cc adds -arch arm64 which this clang accepts together with -target
  make -j"$(nproc)" build_libs >../openssl-build.log 2>&1 || { tail -30 ../openssl-build.log; exit 1; }
  make install_dev >/dev/null 2>&1 || { echo "install_dev failed"; exit 1; }
  cd "$DEPS"
fi
ls -la "$OSSL_OUT/lib/"
echo "== done"
