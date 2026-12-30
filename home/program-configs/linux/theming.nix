{ config, lib, pkgs, ... }:
let
  inherit (config.catppuccin.cursors) flavor accent;
  cursorVariant = flavor + lib.toSentenceCase accent;
in
{
  # Extends the shared Catppuccin base with Linux-specific theming.
  catppuccin = {
    cursors = {
      enable = true;
      # Default cursor: Catppuccin Mocha Dark instead of the teal accent.
      accent = "dark";
    };
    hyprland.enable = false;
    # hyprlock is themed manually in linux/hyprlock.nix.
    hyprlock.enable = false;

    # Catppuccin-tinted Papirus icons (sets gtk.iconTheme).
    gtk.icon.enable = true;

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

  # GTK widget theme (window colors/buttons).
  gtk = {
    enable = true;
    theme = {
      name = "catppuccin-mocha-teal-standard";
      package = pkgs.catppuccin-gtk.override {
        accents = [ "teal" ];
        variant = "mocha";
      };
    };

    # libadwaita ignores the theme above and only reads its named colors (Catppuccin Mocha, teal).
    gtk4.extraCss = ''
      @define-color accent_color #94e2d5;
      @define-color accent_bg_color #94e2d5;
      @define-color accent_fg_color #11111b;
      @define-color destructive_color #f38ba8;
      @define-color destructive_bg_color #f38ba8;
      @define-color destructive_fg_color #11111b;
      @define-color success_color #a6e3a1;
      @define-color success_bg_color #a6e3a1;
      @define-color success_fg_color #11111b;
      @define-color warning_color #f9e2af;
      @define-color warning_bg_color #f9e2af;
      @define-color warning_fg_color #11111b;
      @define-color error_color #f38ba8;
      @define-color error_bg_color #f38ba8;
      @define-color error_fg_color #11111b;
      @define-color window_bg_color #1e1e2e;
      @define-color window_fg_color #cdd6f4;
      @define-color view_bg_color #181825;
      @define-color view_fg_color #cdd6f4;
      @define-color headerbar_bg_color #181825;
      @define-color headerbar_fg_color #cdd6f4;
      @define-color headerbar_backdrop_color #1e1e2e;
      @define-color sidebar_bg_color #181825;
      @define-color sidebar_fg_color #cdd6f4;
      @define-color sidebar_backdrop_color #181825;
      @define-color card_bg_color #313244;
      @define-color card_fg_color #cdd6f4;
      @define-color dialog_bg_color #1e1e2e;
      @define-color dialog_fg_color #cdd6f4;
      @define-color popover_bg_color #313244;
      @define-color popover_fg_color #cdd6f4;
      @define-color thumbnail_bg_color #313244;
      @define-color thumbnail_fg_color #cdd6f4;
    '';
  };

  dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";

  home.pointerCursor = {
    enable = true;
    # The stock package always builds all 64 flavor and accent combinations.
    package = lib.mkForce (config.catppuccin.sources.cursors.overrideAttrs {
      outputs = [ cursorVariant "out" ];
      buildPhase = ''
        runHook preBuild
        just build ${flavor} ${accent}
        runHook postBuild
      '';
    }).${cursorVariant};
    gtk.enable = true;
    hyprcursor.enable = true;
    size = 24;
  };
}
