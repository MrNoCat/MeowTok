#!/usr/bin/env bash
# MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
# One-time environment for MeowTok/Claudetok on CachyOS (or any Linux with podman + distrobox).
# Recreates the old WSL Ubuntu 24.04 setup as a distrobox container "meowtok" (shared $HOME, same paths).
#   host:      sudo pacman -S --needed podman distrobox zip
#   then:      bash ~/Claudetok/tools/setup-linux.sh            (creates the box, runs itself inside)
# Expects SDKs unpacked from the backup in $MEOWTOK_EXTRAS/sdks (default ~/.meowtok-extract/extras/sdks).
set -u
BOX=meowtok
EXTRAS="${MEOWTOK_EXTRAS:-$HOME/.meowtok-extract/extras}"

if [ -z "${CONTAINER_ID:-}" ] && [ ! -f /run/.containerenv ]; then
  command -v distrobox >/dev/null || { echo "install podman + distrobox first"; exit 1; }
  distrobox list | grep -qw "$BOX" || distrobox create -Y -n "$BOX" -i docker.io/library/ubuntu:24.04 || exit 1
  exec distrobox enter "$BOX" -- bash "$(realpath "$0")"
fi

echo "== apt packages"
sudo DEBIAN_FRONTEND=noninteractive apt-get update -qq
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
  build-essential git curl wget zip unzip xz-utils file binutils perl fakeroot rsync \
  python3 python3-pip python3-venv python3-pil pipx \
  libssl-dev zlib1g-dev libxml2 libedit2 libncurses6 libtinfo6 libcurl4t64 libsqlite3-0 libz3-4 \
  ca-certificates >/dev/null || exit 1

echo "== Node.js 20+"
if ! command -v node >/dev/null || [ "$(node -p 'process.versions.node.split(".")[0]')" -lt 20 ]; then
  NV=v22.11.0
  curl -fsSL "https://nodejs.org/dist/$NV/node-$NV-linux-x64.tar.xz" | sudo tar -xJ -C /usr/local --strip-components=1 || exit 1
fi
node -v; npx -v

echo "== Theos"
export THEOS="$HOME/theos"
if [ ! -d "$THEOS/makefiles" ]; then
  git clone --recursive https://github.com/theos/theos.git "$THEOS" || exit 1
fi
if [ ! -x "$THEOS/toolchain/linux/iphone/bin/clang" ]; then
  mkdir -p "$THEOS/toolchain"
  curl -fsSL https://github.com/L1ghtmann/llvm-project/releases/latest/download/iOSToolchain-x86_64.tar.xz \
    | tar -xJ -C "$THEOS/toolchain" || exit 1
fi
# This clang links libtinfo.so.5, which Ubuntu 24.04 no longer ships: take libtinfo5 from 22.04.
if ldd "$THEOS/toolchain/linux/iphone/bin/clang" | grep -q 'libtinfo.so.5 => not found'; then
  T=$(mktemp -d)
  curl -fsSL --proto '=https' --proto-redir '=https' -o "$T/t5.deb" \
    https://archive.ubuntu.com/ubuntu/pool/universe/n/ncurses/libtinfo5_6.3-2ubuntu0.3_amd64.deb \
    && sudo dpkg -i "$T/t5.deb"
  rc=$?
  rm -rf "$T"
  [ $rc -eq 0 ] || exit 1
fi
mkdir -p "$THEOS/sdks"
for s in iPhoneOS16.5.sdk iPhoneOS15.6.sdk; do
  [ -d "$THEOS/sdks/$s" ] || cp -a "$EXTRAS/sdks/$s" "$THEOS/sdks/" || { echo "SDK $s missing in $EXTRAS/sdks"; exit 1; }
done
grep -q 'export THEOS=' "$HOME/.bashrc" 2>/dev/null || echo 'export THEOS=~/theos' >> "$HOME/.bashrc"

echo "== ldid"
if ! command -v ldid >/dev/null && [ ! -x "$HOME/.local/bin/ldid" ]; then
  mkdir -p "$HOME/.local/bin"
  curl -fsSL -o "$HOME/.local/bin/ldid" https://github.com/ProcursusTeam/ldid/releases/latest/download/ldid_linux_x86_64 \
    && chmod +x "$HOME/.local/bin/ldid" || exit 1
fi

echo "== ipsw (blacktop) — used by tools/analysis verify scripts (ipsw macho info)"
if [ ! -x "$HOME/.local/bin/ipsw" ]; then
  U=$(curl -fsSL https://api.github.com/repos/blacktop/ipsw/releases/latest | python3 -I -c \
    'import json,sys;print([a["browser_download_url"] for a in json.load(sys.stdin)["assets"] if a["name"].startswith("ipsw_") and a["name"].endswith("_linux_x86_64.tar.gz")][0])') || exit 1
  T=$(mktemp -d); curl -fsSL "$U" | tar xz -C "$T" && install -m755 "$T/ipsw" "$HOME/.local/bin/ipsw" || exit 1
fi

echo "== cyan (pyzule-rw) + Pillow"
if [ ! -x "$HOME/.local/bin/cyan" ]; then
  pipx install --force https://github.com/asdfzxcvbn/pyzule-rw/archive/main.zip || exit 1
  pipx inject cyan pillow || exit 1
fi

echo "== Swift toolchain for the patcher"
bash "$HOME/Claudetok/patcher/scripts/setup-toolchain.sh" || exit 1

echo "== versions"
"$THEOS/toolchain/linux/iphone/bin/clang" --version | head -1
"$HOME/.local/bin/cyan" --help >/dev/null 2>&1 && echo "cyan ok"
echo "== done"
