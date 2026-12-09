#!/usr/bin/env python3
# MeowPatcher 2.0 — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
"""Validates that every L("...") key in patcher/Sources has an English translation in MeowL10n.swift."""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PATCHER_DIR = os.path.dirname(HERE)
SOURCES_DIR = os.path.join(PATCHER_DIR, "Sources")
L10N_FILE = os.path.join(SOURCES_DIR, "Core", "MeowL10n.swift")
LIT = r'"((?:[^"\\]|\\.)*)"'


def collect_keys():
    keys = set()
    for root, _, files in os.walk(SOURCES_DIR):
        for fn in files:
            if not fn.endswith(".swift") or fn == "MeowL10n.swift":
                continue
            src = open(os.path.join(root, fn), encoding="utf-8").read()
            for m in re.finditer(r'\bL\(\s*' + LIT + r'\s*\)', src):
                k = m.group(1)
                if re.search(r'[А-Яа-яЁё]', k):
                    keys.add(k)
    return keys


def parse_en_table():
    src = open(L10N_FILE, encoding="utf-8").read()
    table = {}
    for m in re.finditer(r'^\s*' + LIT + r'\s*:\s*' + LIT + r',?\s*$', src, re.M):
        table[m.group(1)] = m.group(2)
    return table


def main():
    used = collect_keys()
    table = parse_en_table()
    missing = sorted(used - set(table.keys()))
    if missing:
        for k in missing:
            print(f"en: missing translation: {k}")
        print(f"{len(used)} keys, {len(missing)} missing")
        return 1
    print(f"MeowPatcher l10n: {len(used)} keys, OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
