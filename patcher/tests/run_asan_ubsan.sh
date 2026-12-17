#!/usr/bin/env bash
# MeowTok — Compile & run C++ ZSign security + fuzzing harness under ASan, UBSan, and LeakSanitizer.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ZSIGN="$ROOT/patcher/vendor/zsign/src"
MINIZIP="$ZSIGN/third-party/minizip"
TEST_SRC="$ROOT/patcher/tests/zsign_security_test.cpp"
OUT_BIN="$(mktemp -t zsign_asan_test.XXXXXX)"
trap 'rm -f "$OUT_BIN"' EXIT

CXX="${CXX:-clang++}"
CC="${CC:-clang}"
if ! command -v "$CXX" >/dev/null 2>&1; then
  CXX="g++"
  CC="gcc"
fi

echo "== Compiling ZSign ASan/UBSan security & fuzz harness with $CXX =="
SAN_FLAGS="-O1 -g -fno-omit-frame-pointer -fsanitize=address,undefined -fno-sanitize-recover=all"
INC_FLAGS="-I$ZSIGN -I$ZSIGN/common -I$MINIZIP"

TMP_OBJ_DIR="$(mktemp -d)"
trap 'rm -rf "$OUT_BIN" "$TMP_OBJ_DIR"' EXIT

# Compile third-party minizip C sources with ASan (avoid legacy C idiom false positives under UBSan)
for cfile in "$MINIZIP/ioapi.c" "$MINIZIP/unzip.c" "$MINIZIP/zip.c"; do
  base="$(basename "$cfile" .c)"
  "$CC" -O1 -g -fno-omit-frame-pointer -fsanitize=address $INC_FLAGS -DNOCRYPT -DNOUNCRYPT -c "$cfile" -o "$TMP_OBJ_DIR/${base}.o"
done

# Compile ZSign C++ sources + test harness with sanitizers
"$CXX" -std=c++17 $SAN_FLAGS $INC_FLAGS -DNOCRYPT -DNOUNCRYPT \
  -Wall -Wextra -Wno-unused-parameter -Wno-deprecated-declarations \
  "$TEST_SRC" \
  "$ZSIGN/archo.cpp" \
  "$ZSIGN/macho.cpp" \
  "$ZSIGN/signing.cpp" \
  "$ZSIGN/openssl.cpp" \
  "$ZSIGN/certcheck.cpp" \
  "$ZSIGN/common/archive.cpp" \
  "$ZSIGN/common/fs.cpp" \
  "$ZSIGN/common/sha.cpp" \
  "$ZSIGN/common/json.cpp" \
  "$ZSIGN/common/log.cpp" \
  "$ZSIGN/common/timer.cpp" \
  "$ZSIGN/common/util.cpp" \
  "$TMP_OBJ_DIR/ioapi.o" \
  "$TMP_OBJ_DIR/unzip.o" \
  "$TMP_OBJ_DIR/zip.o" \
  -lcrypto -lz -lpthread \
  -o "$OUT_BIN"

echo "== Running ZSign ASan/UBSan/LSan security & fuzz suite =="
ASAN_OPTIONS="detect_leaks=1:halt_on_error=1:abort_on_error=1" \
UBSAN_OPTIONS="print_stacktrace=1:halt_on_error=1" \
  "$OUT_BIN"
