{ lib, oxytide, palette, pkgs, ... }:
let
  inherit (palette) hex;

  # Oxytide has no import for themes, so Flood's layout is taken from its source.
  flood = lib.importTOML "${oxytide}/src/theme/flood.toml";

  theme = flood // {
    name = "Black Metal";
    description = "Flood in the colors of ${palette.name}.";
    colors = {
      source = "fixed";
      recipe = "duo";
      dark = hex.bg;
      mid = hex.base0F;
      light = hex.fg;
      text_dim = hex.dim;
      text_weak = hex.base0D;
      accent = hex.accent;
      accent_dim = hex.line;
      on_accent = hex.onAccent;
      panel = hex.panel;
      panel_clear = "${hex.panel} 60%";
      panel_solid = hex.panel;
      card = hex.panel;
      card_hover = hex.surface;
      line = hex.line;
      edge = hex.line;
      menu_edge = hex.base0F;
      code_ground = hex.surface;
      danger = hex.alert;
      warn = hex.warn;
      ok = hex.ok;
    };
  };

  configDir =
    if pkgs.stdenv.hostPlatform.isDarwin then "Library/Application Support" else ".config";
in
{
  # Picked in Settings → Appearance: Oxytide rewrites its settings.json itself.
  home.file."${configDir}/oxytide/themes/black-metal.toml".source =
    (pkgs.formats.toml { }).generate "black-metal.toml" theme;
}
