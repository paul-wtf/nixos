{ config, pkgs, ... }:
let
  players = "oxytide,tidal-hifi,%any";

  # Prints the path of the cached cover, or nothing (hyprlock then draws no image).
  cover = pkgs.writeShellScript "lock-cover" ''
    export PATH=${pkgs.lib.makeBinPath (with pkgs; [ playerctl curl coreutils findutils ])}
    url=$(playerctl -p ${players} metadata mpris:artUrl 2>/dev/null) || exit 0
    case "$url" in
      file://*) echo "''${url#file://}"; exit 0 ;;
      http*) ;;
      *) exit 0 ;;
    esac
    dir="''${XDG_CACHE_HOME:-$HOME/.cache}/lock-cover"
    mkdir -p "$dir"
    ext="''${url##*.}"
    case "$ext" in png|jpg|jpeg|webp) ;; *) ext=jpg ;; esac
    f="$dir/$(printf '%s' "$url" | sha1sum | cut -c1-16).$ext"
    if [ ! -s "$f" ]; then
      tmp=$(mktemp "$dir/.tmp.XXXXXX")
      trap 'rm -f "$tmp"' EXIT
      curl -sfL --max-time 5 -o "$tmp" "$url" && [ -s "$tmp" ] && mv -f "$tmp" "$f" || exit 0
    fi
    find "$dir" -maxdepth 1 -type f -mtime +30 -delete 2>/dev/null || true
    echo "$f"
  '';
in
{
  # Lockscreen in Catppuccin Mocha with the shell's accent (themed manually,
  # catppuccin.hyprlock is off). Background is the blurred system wallpaper.
  # Authentication needs the PAM service from common/hyprlock.nix.
  # Lock via Super+L (keybind in hypr/binds.lua).
  programs.hyprlock = {
    enable = true;

    settings = {
      # Quickshell writes its accent into the sourced file. Without the file
      # hyprlock only logs the failed source and keeps this teal.
      "$accent" = "rgb(94e2d5)";
      source = "~/.local/state/quickshell/accent-hyprlock.conf";

      general = {
        hide_cursor = true;
        ignore_empty_input = true;
      };

      # ── Background: blurred wallpaper, slightly darkened ─────────────────────
      background = [{
        # Quickshell's Theme.qml links this to the wallpaper.
        path = "${config.home.homeDirectory}/.local/state/quickshell/wallpaper.png";
        color = "rgb(1e1e2e)";
        blur_passes = 3;
        blur_size = 8;
        brightness = 0.75;
        contrast = 0.9;
        vibrancy = 0.17;
      }];

      # ── Input field ──────────────────────────────────────────────────────────
      input-field = [{
        monitor = "";
        size = "300, 54";
        position = "0, -55";
        halign = "center";
        valign = "center";

        outline_thickness = 2;
        rounding = 14;
        dots_size = 0.25;
        dots_spacing = 0.3;
        dots_center = true;
        fade_on_empty = false;

        outer_color = "$accent";
        inner_color = "rgb(1e1e2e)";   # base
        font_color  = "rgb(cdd6f4)";   # text
        check_color = "rgb(89b4fa)";   # blue while checking
        fail_color  = "rgb(f38ba8)";   # red on failure

        placeholder_text = "󰌾  Locked";
        fail_text = "󰗠  Wrong ($ATTEMPTS)";

        shadow_passes = 2;
        shadow_size = 4;
      }];

      # ── Labels: clock, date, greeting, battery (laptop only) ─────────────────
      label = [
        # Big clock
        {
          monitor = "";
          text = ''cmd[update:1000] date +"%H:%M"'';
          font_family = "JetBrainsMono Nerd Font";
          font_size = 112;
          color = "$accent";
          position = "0, 190";
          halign = "center";
          valign = "center";
          shadow_passes = 3;
          shadow_size = 8;
          shadow_color = "rgba(0,0,0,0.6)";
        }
        # Date
        {
          monitor = "";
          text = ''cmd[update:60000] date +"%A, %-d. %B"'';
          font_family = "JetBrainsMono Nerd Font";
          font_size = 20;
          color = "rgb(a6adc8)";
          position = "0, 95";
          halign = "center";
          valign = "center";
        }
        # Greeting
        {
          monitor = "";
          text = "Welcome back, Paul";
          font_family = "JetBrainsMono Nerd Font";
          font_size = 15;
          color = "$accent";
          position = "0, 25";
          halign = "center";
          valign = "center";
        }
        # Battery - only if BAT0 exists (empty on the desktop -> invisible)
        {
          monitor = "";
          text = ''cmd[update:5000] cap=$(cat /sys/class/power_supply/BAT0/capacity 2>/dev/null); [ -n "$cap" ] && echo "󰁹  $cap%"'';
          font_family = "JetBrainsMono Nerd Font";
          font_size = 15;
          color = "rgb(a6adc8)";
          position = "0, 55";
          halign = "center";
          valign = "bottom";
        }
        # Now playing
        {
          monitor = "";
          text = ''cmd[update:2000] a=$(playerctl -p ${players} metadata artist 2>/dev/null); t=$(playerctl -p ${players} metadata title 2>/dev/null); [ -n "$t" ] && echo "''${a:+$a · }$t"'';
          font_family = "JetBrainsMono Nerd Font";
          font_size = 14;
          color = "rgb(cdd6f4)";
          position = "0, 105";
          halign = "center";
          valign = "bottom";
        }
      ];

      image = [{
        monitor = "";
        size = 110;
        rounding = 12;
        border_size = 2;
        border_color = "$accent";
        reload_time = 2;
        reload_cmd = "${cover}";
        position = "0, 150";
        halign = "center";
        valign = "bottom";
      }];
    };
  };
}
