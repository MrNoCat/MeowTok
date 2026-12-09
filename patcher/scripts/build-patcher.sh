#!/usr/bin/env bash
# MeowPatcher 2.0 — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
set -u
export THEOS="${THEOS:-$HOME/theos}"
export PATH="$HOME/patcher-deps/swift-tc/linux/iphone/bin:$PATH"
HERE="$(cd "$(dirname "$0")/.." && pwd)"
cd "$HERE" || exit 1

make clean >/dev/null 2>&1
make package FINALPACKAGE=1 > build.log 2>&1
rc=$?
grep -E 'error:|warning: unre|Undefined symbols|ld: ' build.log | head -40
tail -5 build.log
[ $rc -eq 0 ] || { echo "BUILD FAILED (see patcher/build.log)"; exit $rc; }
ls -la packages/*.ipa
