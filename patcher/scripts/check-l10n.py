#!/usr/bin/env python3
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
"""Checks that every Russian source string has en/be/uk translations (Sources/App/Strings*.swift).

Keys: T("…") literals in Swift, the templates in L10n.bridgeTemplates, and the fixed Fail()/Warn() messages
of Bridge/ZSignBridge.cpp (translated line by line in L10n.bridge). Also checks %@ counts match.
Usage: python3 -I patcher/scripts/check-l10n.py [--list]
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
P = os.path.dirname(HERE)
LIT = r'"((?:[^"\\]|\\.)*)"'


def swift_files():
    for d, _, files in os.walk(os.path.join(P, "Sources")):
        for f in files:
            if f.endswith(".swift"):
                yield os.path.join(d, f)


def keys():
    out = set()
    for f in swift_files():
        if os.path.basename(f).startswith("Strings"):
            continue
        src = open(f, encoding="utf-8").read()
        for m in re.finditer(r'\bT\(\s*' + LIT, src):
            out.add(m.group(1))
        if f.endswith("Localization.swift"):
            for m in re.finditer(r'\(\s*"\^[^\n]*?",\s*\n?\s*' + LIT + r'\s*\)', src):
                out.add(m.group(1))
    cpp = open(os.path.join(P, "Bridge", "ZSignBridge.cpp"), encoding="utf-8").read()
    for m in re.finditer(r'\b(?:Fail|Warn)\(((?:\s*' + LIT + r')+)\s*[,)]', cpp):
        out.add("".join(re.findall(LIT, m.group(1))))
    return {k for k in out if re.search("[А-Яа-яЁё]", k)}


def table(lang):
    src = open(os.path.join(P, "Sources", "App", f"Strings+{lang}.swift"), encoding="utf-8").read()
    pairs = re.findall(r'^\s*' + LIT + r'\s*:\s*' + LIT + r',?\s*$', src, re.M)
    t = {}
    for k, v in pairs:
        if k in t:
            print(f"{lang}: duplicate key: {k[:70]}")
        t[k] = v
    return t


def main():
    ks = keys()
    if "--list" in sys.argv:
        for k in sorted(ks):
            print(k)
        print(f"{len(ks)} keys", file=sys.stderr)
        return 0
    bad = 0
    for lang in ("en", "be", "uk"):
        t = table(lang)
        for k in sorted(ks - t.keys()):
            print(f"{lang}: missing: {k}")
            bad += 1
        for k in sorted(t.keys() - ks):
            print(f"{lang}: unused: {k[:70]}")
        for k in ks & t.keys():
            if k.count("%@") != t[k].count("%@"):
                print(f"{lang}: %@ count differs: {k[:70]}")
                bad += 1
            # "Готовые IPA" is the real folder name in Files (PatcherModel.builtDir), quoted as is.
            if re.search("[А-Яа-яЁё]", t[k].replace("Готовые IPA", "")) and lang == "en":
                print(f"en: Cyrillic in translation: {k[:70]}")
                bad += 1
    print(f"{len(ks)} keys, {'OK' if bad == 0 else f'{bad} problems'}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
