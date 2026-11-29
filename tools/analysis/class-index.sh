#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# Dumps the Objective-C class list and Swift type names of MusicallyCore into $OUT
# so later searches run on text files instead of re-parsing the 700 MB binary.
# Usage: class-index.sh <path/to/Name.app> [out_dir]
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
APP="$1"
OUT="${2:-$HOME/work/index}"
BIN="$APP/Frameworks/MusicallyCore.framework/MusicallyCore"
mkdir -p "$OUT"

time ipsw class-dump "$BIN" > "$OUT/MusicallyCore.objc.h" 2> "$OUT/class-dump.err" || true
echo "objc dump: $(du -h "$OUT/MusicallyCore.objc.h" | cut -f1), lines $(wc -l < "$OUT/MusicallyCore.objc.h")"
grep -oE '^@interface [A-Za-z0-9_]+' "$OUT/MusicallyCore.objc.h" | cut -d' ' -f2 | sort -u > "$OUT/objc-classes.txt"
grep -oE '^@protocol [A-Za-z0-9_]+' "$OUT/MusicallyCore.objc.h" | cut -d' ' -f2 | sort -u > "$OUT/objc-protocols.txt"
echo "objc classes: $(wc -l < "$OUT/objc-classes.txt"), protocols: $(wc -l < "$OUT/objc-protocols.txt")"

time ipsw swift-dump "$BIN" > "$OUT/MusicallyCore.swift.txt" 2> "$OUT/swift-dump.err" || true
echo "swift dump: $(du -h "$OUT/MusicallyCore.swift.txt" | cut -f1), lines $(wc -l < "$OUT/MusicallyCore.swift.txt")"
tail -3 "$OUT/class-dump.err" "$OUT/swift-dump.err"
