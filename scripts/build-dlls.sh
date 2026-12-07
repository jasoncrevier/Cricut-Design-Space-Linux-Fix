#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 visner
#
# Build the three patched DLLs (README Step 4) for the Wine that `wine --version` reports.
# Usage: build-dlls.sh [work folder, default ~/cricut-wine]
# Prints only the build folder on stdout (for BUILD="$(...)"); messages go to stderr.
#
# The DLLs must come from the same Wine version as the one that runs Design Space, so this downloads
# that version's source from WineHQ, applies the matching patch and builds only the three DLLs.
# Toolchain: on NixOS, the build environment of nixpkgs' Wine (it has the MinGW cross-compilers);
# elsewhere, gcc/make/flex/bison from the distro plus llvm-mingw for the Windows side.
set -e
REPO="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${1:-$HOME/cricut-wine}"
LLVM_MINGW=llvm-mingw-20260922-ucrt-ubuntu-22.04-x86_64
CONFIGURE_FLAGS=(--enable-archs=i386,x86_64 --disable-tests
  --without-x --without-wayland --without-freetype --without-fontconfig
  --without-vulkan --without-opengl --without-gstreamer --without-ffmpeg
  --without-pulse --without-alsa --without-oss --without-coreaudio
  --without-cups --without-dbus --without-gnutls --without-krb5
  --without-netapi --without-sane --without-usb --without-v4l2
  --without-udev --without-sdl --without-pcap --without-pcsclite
  --without-capi --without-gphoto --without-inotify --without-xinerama)

# "wine-11.0" or "wine-11.20 (Staging)" -> 11.0 / 11.20. Staging builds use the plain source:
# none of the staging patches touch these three DLLs.
V="$(wine --version | sed -n 's/^wine-\([0-9]\+\.[0-9]\+\).*/\1/p')"
[ -n "$V" ] || { echo "Couldn't read the Wine version from: $(wine --version)" >&2; exit 1; }
case "$V" in
    *.0) DIR="$V";  PATCH="$REPO/patches/wine-11.0-cricut.patch" ;;
    *)   DIR="${V%%.*}.x"; PATCH="$REPO/patches/wine-cricut.patch" ;;
esac
[[ "$V" == 11.* ]] || echo "Warning: the patches were made for Wine 11; $V may not apply" >&2
echo "Building patched DLLs for Wine $V with $(basename "$PATCH")" >&2

mkdir -p "$WORK" && cd "$WORK"
SRC="wine-$V"
if [ ! -d "$SRC" ]; then
    [ -f "$SRC.tar.xz" ] || curl -fL --progress-bar -o "$SRC.tar.xz" "https://dl.winehq.org/wine/source/$DIR/$SRC.tar.xz"
    tar xf "$SRC.tar.xz"
    (cd "$SRC" && patch -p1 < "$PATCH") >&2
fi
BUILD="$WORK/build-$V"
mkdir -p "$BUILD"

build() {
    cd "$BUILD"
    [ -f Makefile ] || "../$SRC/configure" "${CONFIGURE_FLAGS[@]}" > configure.log 2>&1 \
        || { echo "configure failed, see $BUILD/configure.log" >&2; return 1; }
    make -j"$(nproc)" dlls/propsys/all dlls/windows.devices.enumeration/all dlls/gdiplus/all > make.log 2>&1 \
        || { echo "make failed, see $BUILD/make.log" >&2; return 1; }
}

if [ -e /etc/NIXOS ] && command -v nix >/dev/null; then
    # NixOS: no FHS toolchain and llvm-mingw's prebuilt binaries won't run. nixpkgs' Wine build
    # environment has gcc, flex, bison and both MinGW cross-compilers.
    export -f build; export BUILD SRC; export CONFIGURE_FLAGS_STR="${CONFIGURE_FLAGS[*]}"
    nix --extra-experimental-features 'nix-command flakes' develop nixpkgs#wineWow64Packages.stable -c bash -c '
        CONFIGURE_FLAGS=($CONFIGURE_FLAGS_STR); build' >&2
else
    for tool in gcc make flex bison patch; do
        command -v "$tool" >/dev/null || { echo "Missing $tool: install gcc make flex bison patch (README Step 4)" >&2; exit 1; }
    done
    if [ ! -d "$LLVM_MINGW" ]; then
        curl -fL --progress-bar -o "$LLVM_MINGW.tar.xz" \
            "https://github.com/mstorsjo/llvm-mingw/releases/download/20260922/$LLVM_MINGW.tar.xz"
        tar xf "$LLVM_MINGW.tar.xz"
    fi
    export PATH="$WORK/$LLVM_MINGW/bin:$PATH"
    build >&2
fi

for dll in propsys windows.devices.enumeration gdiplus; do
    for arch in i386 x86_64; do
        [ -f "$BUILD/dlls/$dll/$arch-windows/$dll.dll" ] || { echo "Build finished but $arch/$dll.dll is missing" >&2; exit 1; }
    done
done
echo "Built in $BUILD" >&2
echo "$BUILD"
