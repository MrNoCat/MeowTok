# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
"""Prints a summary of an unpacked .app bundle: identity, versions, extensions, frameworks.

Usage: python3 -I ipa_info.py <path/to/Name.app>
"""
import os
import plistlib
import sys


def load_plist(path):
    with open(path, "rb") as f:
        return plistlib.load(f)


def dir_size_mb(path):
    total = 0
    for root, _, files in os.walk(path):
        for name in files:
            fp = os.path.join(root, name)
            if not os.path.islink(fp):
                total += os.path.getsize(fp)
    return round(total / 1024 / 1024, 1)


def main():
    app = sys.argv[1]
    info = load_plist(os.path.join(app, "Info.plist"))

    print("== App")
    for key in (
        "CFBundleIdentifier",
        "CFBundleDisplayName",
        "CFBundleShortVersionString",
        "CFBundleVersion",
        "MinimumOSVersion",
        "CFBundleExecutable",
        "DTPlatformVersion",
        "DTSDKName",
        "DTXcode",
        "UIDeviceFamily",
        "UIRequiredDeviceCapabilities",
    ):
        print(f"{key}: {info.get(key)}")

    exe = os.path.join(app, info["CFBundleExecutable"])
    print(f"executable_size_mb: {round(os.path.getsize(exe) / 1024 / 1024, 1)}")

    schemes = [
        s for t in info.get("CFBundleURLTypes", []) for s in t.get("CFBundleURLSchemes", [])
    ]
    print(f"url_schemes ({len(schemes)}): {', '.join(schemes[:40])}")
    print(f"background_modes: {info.get('UIBackgroundModes')}")
    print(f"bg_task_ids: {info.get('BGTaskSchedulerPermittedIdentifiers')}")
    print(f"app_groups_hint: {[k for k in info if 'Group' in k]}")

    plugins = os.path.join(app, "PlugIns")
    print("\n== Extensions (PlugIns)")
    if os.path.isdir(plugins):
        for name in sorted(os.listdir(plugins)):
            p = os.path.join(plugins, name, "Info.plist")
            if os.path.exists(p):
                pi = load_plist(p)
                point = pi.get("NSExtension", {}).get("NSExtensionPointIdentifier")
                print(f"{name}: {pi.get('CFBundleIdentifier')} [{point}] {dir_size_mb(os.path.join(plugins, name))}MB")

    for sub in ("Extensions", "Watch", "AppClips"):
        if os.path.isdir(os.path.join(app, sub)):
            print(f"has {sub}/: {os.listdir(os.path.join(app, sub))}")

    fw = os.path.join(app, "Frameworks")
    print("\n== Frameworks / dylibs")
    if os.path.isdir(fw):
        rows = [(dir_size_mb(os.path.join(fw, n)) if os.path.isdir(os.path.join(fw, n))
                 else round(os.path.getsize(os.path.join(fw, n)) / 1024 / 1024, 1), n)
                for n in os.listdir(fw)]
        for size, name in sorted(rows, reverse=True):
            print(f"{size:>8}MB  {name}")

    print("\n== Top-level non-resource files")
    for name in sorted(os.listdir(app)):
        lower = name.lower()
        if lower.endswith((".dylib", ".mobileprovision", ".deb")) or name in ("_CodeSignature", "SC_Info"):
            print(name)


if __name__ == "__main__":
    main()
