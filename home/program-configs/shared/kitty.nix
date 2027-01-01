{ pkgs, palette, ... }:
{
  programs.kitty = {
    enable = true;
    settings = {
      font_family      = "JetBrainsMono Nerd Font";
      bold_font        = "auto";
      italic_font      = "auto";
      bold_italic_font = "auto";
      font_size        = 11;

      background_opacity = if pkgs.stdenv.hostPlatform.isDarwin then 0.80 else 0.95;
      # On macOS kitty renders the blur itself (native API), independent of the
      # compositor. Under Hyprland the compositor handles the blur.
      background_blur = 32;

      # No window decorations (titlebar/traffic-light buttons) — fits the tiling WM.
      hide_window_decorations = "yes";

      # macOS: quit the app when the last window closes.
      macos_quit_when_last_window_closed = "yes";

      cursor_trail = 3;
      cursor_trail_decay = "0.1 0.4";
      cursor_trail_start_threshold = 0;
    } // (with palette.hex; {
      background = bg;
      foreground = fg;
      cursor = fg;
      cursor_text_color = bg;
      selection_background = line;
      selection_foreground = fg;
      url_color = dim;
      active_border_color = accent;
      inactive_border_color = surface;
      bell_border_color = warn;
      mark1_foreground = bg;
      mark1_background = base08;
      mark2_foreground = bg;
      mark2_background = warn;
      mark3_foreground = bg;
      mark3_background = alert;
      active_tab_foreground = onAccent;
      active_tab_background = accent;
      inactive_tab_foreground = dim;
      inactive_tab_background = panel;
      tab_bar_background = bg;

      color0 = base00;
      color1 = base08;
      color2 = base0B;
      color3 = base0A;
      color4 = base0D;
      color5 = base0E;
      color6 = base0C;
      color7 = base05;
      color8 = muted;
      color9 = base08;
      color10 = base0B;
      color11 = base0A;
      color12 = base0D;
      color13 = base0E;
      color14 = base0C;
      color15 = base07;
    });

    # macOS: skhd passes alt+shift+q through to kitty (yabai cannot close
    # windows without a close button), kitty closes the OS window itself.
    keybindings = {
      "alt+shift+q" = "close_os_window";
    };
  };
}
