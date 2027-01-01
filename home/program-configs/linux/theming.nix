{ config, lib, pkgs, palette, ... }:
let
  inherit (palette.hex) bg panel surface fg accent onAccent alert warn ok;

  # libadwaita ignores gtk.theme and only reads these names; adw-gtk3 reads the same ones.
  namedColors = ''
    @define-color accent_color ${accent};
    @define-color accent_bg_color ${accent};
    @define-color accent_fg_color ${onAccent};
    @define-color destructive_color ${alert};
    @define-color destructive_bg_color ${alert};
    @define-color destructive_fg_color ${onAccent};
    @define-color success_color ${ok};
    @define-color success_bg_color ${ok};
    @define-color success_fg_color ${onAccent};
    @define-color warning_color ${warn};
    @define-color warning_bg_color ${warn};
    @define-color warning_fg_color ${onAccent};
    @define-color error_color ${alert};
    @define-color error_bg_color ${alert};
    @define-color error_fg_color ${onAccent};
    @define-color window_bg_color ${bg};
    @define-color window_fg_color ${fg};
    @define-color view_bg_color ${bg};
    @define-color view_fg_color ${fg};
    @define-color headerbar_bg_color ${bg};
    @define-color headerbar_fg_color ${fg};
    @define-color headerbar_backdrop_color ${bg};
    @define-color sidebar_bg_color ${panel};
    @define-color sidebar_fg_color ${fg};
    @define-color sidebar_backdrop_color ${panel};
    @define-color secondary_sidebar_bg_color ${panel};
    @define-color secondary_sidebar_fg_color ${fg};
    @define-color secondary_sidebar_backdrop_color ${panel};
    @define-color card_bg_color ${surface};
    @define-color card_fg_color ${fg};
    @define-color dialog_bg_color ${panel};
    @define-color dialog_fg_color ${fg};
    @define-color popover_bg_color ${surface};
    @define-color popover_fg_color ${fg};
    @define-color thumbnail_bg_color ${surface};
    @define-color thumbnail_fg_color ${fg};
  '';

  # QPalette::ColorRole order; the scheme file has no names. Qt 6 has Accent
  # after these, which qt6ct copies from Highlight when the file leaves it out.
  qtRoles = [
    "WindowText" "Button" "Light" "Midlight" "Dark" "Mid"
    "Text" "BrightText" "ButtonText" "Base" "Window" "Shadow"
    "Highlight" "HighlightedText"
    "Link" "LinkVisited"
    "AlternateBase"
    "NoRole"
    "ToolTipBase" "ToolTipText"
    "PlaceholderText"
  ];

  qtColors = {
    WindowText = palette.fg;
    Button = palette.surface;
    Light = palette.base0F;
    Midlight = palette.line;
    Dark = palette.bg;
    Mid = palette.panel;
    Text = palette.fg;
    BrightText = palette.fg;
    ButtonText = palette.fg;
    # Not bg: Fusion would lose empty checkboxes, radios and fields on the window.
    Base = palette.surface;
    Window = palette.bg;
    Shadow = palette.bg;
    Highlight = palette.accent;
    HighlightedText = palette.onAccent;
    Link = palette.warn;
    LinkVisited = palette.alert;
    AlternateBase = palette.panel;
    NoRole = palette.fg;
    ToolTipBase = palette.surface;
    ToolTipText = palette.fg;
    PlaceholderText = palette.base0D;
  };

  qtDisabledColors = qtColors // {
    WindowText = palette.base0F;
    Text = palette.base0F;
    ButtonText = palette.base0F;
    BrightText = palette.base0F;
    ToolTipText = palette.base0F;
  };

  qtColorScheme =
    let
      row = colors: lib.concatMapStringsSep ", " (role: "#ff${colors.${role}}") qtRoles;
    in
    pkgs.writeText "palette-qtct-colors.conf" ''
      [ColorScheme]
      active_colors=${row qtColors}
      inactive_colors=${row qtColors}
      disabled_colors=${row qtDisabledColors}
    '';

  qtctSettings.Appearance = {
    style = "Fusion";
    custom_palette = true;
    color_scheme_path = "${qtColorScheme}";
    # qtct does not fall back to the GTK icon theme.
    icon_theme = config.gtk.iconTheme.name;
  };
in
{
  catppuccin = {
    cursors.enable = false;
    hyprland.enable = false;
    # hyprlock is themed manually in linux/hyprlock.nix.
    hyprlock.enable = false;

    gtk.icon.enable = false;

    kvantum.enable = false;
  };

  qt = {
    enable = true;
    platformTheme.name = "qtct";
    qt5ctSettings = qtctSettings;
    qt6ctSettings = qtctSettings;
  };

  gtk = {
    enable = true;
    theme = {
      name = "adw-gtk3-dark";
      package = pkgs.adw-gtk3;
    };
    iconTheme = {
      name = "Papirus-Dark";
      package = pkgs.papirus-icon-theme.override { color = "grey"; };
    };
    gtk3.extraCss = namedColors;
    gtk4.extraCss = namedColors;
  };

  dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";

  home.pointerCursor = {
    enable = true;
    # "Catppuccin" is only the theme's name: the cursor is black with a white outline.
    package = pkgs.catppuccin-cursors.mochaDark;
    name = "catppuccin-mocha-dark-cursors";
    gtk.enable = true;
    hyprcursor.enable = true;
    size = 24;
  };
}
