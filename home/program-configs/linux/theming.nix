{ config, pkgs, palette, ... }:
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
in
{
  catppuccin = {
    cursors.enable = false;
    hyprland.enable = false;
    # hyprlock is themed manually in linux/hyprlock.nix.
    hyprlock.enable = false;

    gtk.icon.enable = false;

    # Qt theme via Kvantum.
    kvantum.enable = true;
  };

  # Theme Qt apps (e.g. Prism Launcher) via Kvantum + qt6ct.
  qt = {
    enable = true;
    platformTheme.name = "qtct";
    style = {
      name = "kvantum";
      package = pkgs.kdePackages.qtstyleplugin-kvantum;
    };
    # qt6ct does not fall back to the GTK icon theme.
    qt6ctSettings.Appearance.icon_theme = config.gtk.iconTheme.name;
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
