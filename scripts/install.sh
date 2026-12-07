#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 visner
#
# Run the whole setup (README Steps 1-6) in one go. Safe to run again: finished steps are skipped
# or redone harmlessly. Usage: install.sh [folder with prebuilt patched DLLs]
# Without a DLL folder it builds them for your Wine (scripts/build-dlls.sh).
# Plug in the cutter and switch it on first if you want Step 3 done now; otherwise run
# scripts/cricut-registry.sh later with the machine connected.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
export WINEPREFIX="${WINEPREFIX:-$HOME/Games/cricut}"
APP="$WINEPREFIX/drive_c/users/$USER/AppData/Local/Programs/Cricut Design Space"
say() { printf '\n== %s\n' "$*"; }

command -v wine >/dev/null || { echo "Install Wine first (README: Before you start)"; exit 1; }
echo "Wine: $(wine --version)   Prefix: $WINEPREFIX"

# Serial access: dialout on most distros, uucp on Arch
GRP=dialout; getent group dialout >/dev/null || GRP=uucp
if ! id -nG | tr ' ' '\n' | grep -qx "$GRP"; then
    echo "Warning: you're not in the '$GRP' group, so Design Space can't open the cutter's port."
    if [ -e /etc/NIXOS ]; then
        echo "  NixOS: add \"$GRP\" to users.users.$USER.extraGroups, rebuild, log out and back in."
    else
        echo "  Run: sudo usermod -aG $GRP $USER   then log out and back in."
    fi
fi

say "Step 1: Design Space"
if [ -f "$APP/Cricut Design Space.exe" ]; then
    echo "Already installed; Design Space keeps itself up to date."
else
    INSTALLER="$("$HERE/download-installer.sh" "${XDG_DOWNLOAD_DIR:-$HOME/Downloads}")"
    mkdir -p "$(dirname "$WINEPREFIX")"
    WINEDLLOVERRIDES="mscoree,mshtml=" wine wineboot -i
    WINEDLLOVERRIDES="winemenubuilder.exe=d" wine "$INSTALLER" /S
fi

say "Step 2: launcher, menu entry, web login"
"$HERE/install-launcher.sh"

say "Step 4: patched DLLs"
"$HERE/install-patched-dlls.sh" "${1:-$("$HERE/build-dlls.sh")}"

say "Step 5: raw mode for the cutter's port"
RULE="$HERE/../udev/99-cricut-raw.rules"
if [ -e /etc/NIXOS ]; then
    cat <<NIX
NixOS has no /etc/udev/rules.d. Add this to your configuration and rebuild:

  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="tty", ATTRS{idVendor}=="20d3", RUN+="\${pkgs.coreutils}/bin/stty -F /dev/%k raw -echo -echoe -echok -echoctl -echoke -hupcl"
  '';

Until then the launcher sets raw mode each time Design Space starts.
NIX
elif [ -f /etc/udev/rules.d/99-cricut-raw.rules ] && cmp -s "$RULE" /etc/udev/rules.d/99-cricut-raw.rules; then
    echo "udev rule already installed."
else
    echo "Installing the udev rule (needs sudo):"
    sudo cp "$RULE" /etc/udev/rules.d/ && sudo udevadm control --reload \
        || echo "Skipped. Install it later: sudo cp udev/99-cricut-raw.rules /etc/udev/rules.d/"
fi

say "Step 6: hide the Linux title bar"
wine reg add 'HKCU\Software\Wine\X11 Driver' /v Decorated /d N /f >/dev/null && echo done

say "Step 3: register the cutter on COM3"
if ls /dev/serial/by-id/usb-*Cricut*-if00 >/dev/null 2>&1; then
    "$HERE/cricut-registry.sh"
    wineserver -k 2>/dev/null || true
else
    echo "No Cricut connected. Plug it in, switch it on, then run: $HERE/cricut-registry.sh"
fi

say "Done"
echo "Start Cricut Design Space from your app menu and sign in."
echo "If the window freezes when you maximize it: touch \"$WINEPREFIX/disable-gpu\""
