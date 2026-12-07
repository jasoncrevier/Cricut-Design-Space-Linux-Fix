# SPDX-License-Identifier: GPL-3.0-or-later
# NixOS equivalent of udev/99-cricut-raw.rules plus serial access (README: NixOS).
# Import it from configuration.nix and set the user name:
#   imports = [ ./cricut.nix ];   users.users.<you>.extraGroups = [ "dialout" ];
{ pkgs, ... }:
{
  # Put Cricut USB serial ports (vendor 20d3) in raw mode when they appear. NixOS has no
  # /usr/bin/stty, so the rule points at coreutils in the store.
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="tty", ATTRS{idVendor}=="20d3", RUN+="${pkgs.coreutils}/bin/stty -F /dev/%k raw -echo -echoe -echok -echoctl -echoke -hupcl"
  '';
}
