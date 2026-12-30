{ config, lib, pkgs, dotfiles, ... }:
let
  stateDir = "${config.home.homeDirectory}/.local/state/quickshell";

  # Theme.qml's own output for the teal fallback without a frame.
  rofiSeed = pkgs.writeText "rofi-live.rasi" ''
    * { accent: #94e2d5; selected-bg: #94e2d524; }
    element-text { highlight: bold #94e2d5; }
    window { y-offset: 0px; }
  '';
  hyprlockSeed = pkgs.writeText "accent-hyprlock.conf" ''
    $accent = rgb(94e2d5)
  '';

  # Qt Quick only loads compiled shaders, and the .qsb format follows the Qt
  # version, so they are built here against the Qt that Quickshell runs on.
  # The tree keeps dotfiles' layout: Theme.qml finds ../../wallpapers from the
  # quickshell directory.
  quickshellConfig = pkgs.runCommand "quickshell-config"
    { nativeBuildInputs = [ pkgs.qt6.qtshadertools ]; }
    ''
      mkdir -p $out/.config
      cp -r ${dotfiles}/.config/quickshell $out/.config/quickshell
      chmod -R u+w $out/.config/quickshell
      ln -s ${dotfiles}/wallpapers $out/wallpapers
      for f in $out/.config/quickshell/shaders/*.frag; do
        qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o "$f.qsb" "$f"
      done
    '';
in
{
  home.packages = [ pkgs.libsecret ];

  xdg.configFile."quickshell".source = "${quickshellConfig}/.config/quickshell";

  # rofi and hyprlock read these at start, possibly before Quickshell has written
  # them. `theme` and the rofi-theme.rasi link are from the removed theme switch.
  home.activation.quickshellState = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run mkdir -p "${stateDir}"
    if [ -L "${stateDir}/rofi-theme.rasi" ]; then
      run rm "${stateDir}/rofi-theme.rasi"
    fi
    if [ -f "${stateDir}/theme" ]; then
      run rm "${stateDir}/theme"
    fi
    if [ ! -e "${stateDir}/rofi-live.rasi" ]; then
      run install -m 644 ${rofiSeed} "${stateDir}/rofi-live.rasi"
    fi
    if [ ! -e "${stateDir}/accent-hyprlock.conf" ]; then
      run install -m 644 ${hyprlockSeed} "${stateDir}/accent-hyprlock.conf"
    fi
  '';
}
