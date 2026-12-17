#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# One-time setup on Linux: installs the Theos Swift toolchain (kabiroberai/swift-toolchain-linux,
# the toolchain Theos itself recommends for Linux) and builds a static OpenSSL libcrypto for
# arm64 iOS, which zsign needs. Run: bash $HOME/Claudetok/patcher/scripts/setup-toolchain.sh
set -euo pipefail
export THEOS="${THEOS:-$HOME/theos}"
DEPS="$HOME/patcher-deps"
mkdir -p "$DEPS"
cd "$DEPS" || exit 1

verify_sha256() {
  local file="$1"
  local expected="$2"
  local actual
  actual="$(sha256sum "$file" | awk '{print $1}')"
  if [ "$actual" != "$expected" ]; then
    echo "ERROR: SHA-256 mismatch for $file (expected $expected, got $actual)" >&2
    rm -f "$file"
    exit 1
  fi
}

SWIFT_TC="swift-5.8-ubuntu22.04.tar.xz"
SWIFT_URL="https://github.com/kabiroberai/swift-toolchain-linux/releases/download/v2.3.0/$SWIFT_TC"
SWIFT_SHA256="836280038efc4fcc7195019cf9e2cd21b188200a38a47bbda5d26c4d0e9dee82"
SWIFT_DIR="$DEPS/swift-tc/linux/iphone"
rm -rf "$THEOS/toolchain/linux/iphone-swift"  # leftover of an earlier layout attempt

if [ ! -x "$SWIFT_DIR/bin/swiftc" ]; then
  echo "== downloading Swift toolchain"
  if [ ! -f "$SWIFT_TC" ]; then
    curl -fsSL --proto '=https' --proto-redir '=https' --retry 3 -o "$SWIFT_TC.part" "$SWIFT_URL" || { echo "download failed"; exit 1; }
    verify_sha256 "$SWIFT_TC.part" "$SWIFT_SHA256"
    mv -f "$SWIFT_TC.part" "$SWIFT_TC"
  else
    verify_sha256 "$SWIFT_TC" "$SWIFT_SHA256"
  fi
  # The archive holds linux/host + linux/iphone with relative symlinks between them; keep that
  # layout in its own root so the mod's existing toolchain ($THEOS/toolchain/linux/iphone) is untouched.
  rm -rf "$DEPS/swift-tc" && mkdir -p "$DEPS/swift-tc"
  tar -xJf "$SWIFT_TC" -C "$DEPS/swift-tc" || { echo "untar failed"; exit 1; }
fi
"$SWIFT_DIR/bin/swiftc" --version || { echo "swiftc does not run (missing libs?)"; ldd "$SWIFT_DIR/bin/swift-frontend" | grep 'not found'; exit 1; }

OSSL_VER="3.0.15"
OSSL_SHA256="23c666d0edf20f14249b3d8f0368acaee9ab585b09e1de82107c66e1f3ec9533"
OSSL_OUT="$DEPS/openssl-ios"
if [ ! -f "$OSSL_OUT/lib/libcrypto.a" ]; then
  echo "== building OpenSSL $OSSL_VER (libcrypto, arm64 iOS)"
  if [ ! -f "openssl-$OSSL_VER.tar.gz" ]; then
    curl -fsSL --proto '=https' --proto-redir '=https' --retry 3 -o "openssl-$OSSL_VER.tar.gz.part" \
      "https://github.com/openssl/openssl/releases/download/openssl-$OSSL_VER/openssl-$OSSL_VER.tar.gz" || { echo "openssl download failed"; exit 1; }
    verify_sha256 "openssl-$OSSL_VER.tar.gz.part" "$OSSL_SHA256"
    mv -f "openssl-$OSSL_VER.tar.gz.part" "openssl-$OSSL_VER.tar.gz"
  else
    verify_sha256 "openssl-$OSSL_VER.tar.gz" "$OSSL_SHA256"
  fi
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
