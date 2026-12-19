{ pkgs, dotfiles, ... }:
let
  # Qt Quick only loads compiled shaders, and the .qsb format follows the Qt
  # version, so they are built here against the Qt that Quickshell runs on.
  # The tree keeps dotfiles' layout: Theme.qml finds ../../wallpapers from the
  # quickshell directory.
  config = pkgs.runCommand "quickshell-config"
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

  xdg.configFile."quickshell".source = "${config}/.config/quickshell";
}
