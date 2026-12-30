{ pkgs, dotfiles, ... }:
let
  font = "${pkgs.nerd-fonts.jetbrains-mono}/share/fonts/truetype/NerdFonts/JetBrainsMono/JetBrainsMonoNerdFont-Regular.ttf";
in
{
  # Substitute the hardcoded Nix store font path from dotfiles so font updates
  # and garbage collection cannot break MangoHud.
  xdg.configFile."MangoHud/MangoHud.conf".source = pkgs.runCommand "MangoHud.conf" { } ''
    sed -E 's|^font_file=.*|font_file=${font}|' \
      ${dotfiles}/.config/MangoHud/MangoHud.conf > $out
  '';
  xdg.configFile."MangoHud/presets.conf".source = "${dotfiles}/.config/MangoHud/presets.conf";
}
