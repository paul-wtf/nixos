{ lib, ... }:
let
  # Shared HDR pipeline settings for both HDR-capable monitors (the laptop
  # panel in hosts/laptop/hyprland-monitors.nix uses the same values).
  hdr = {
    bitdepth = 10; cm = "hdredid";
    sdr_min_luminance = 0.005; sdr_max_luminance = 250;
    min_luminance = 0; max_luminance = 1000; sdr_eotf = "gamma22";
  };
in
{
  wayland.windowManager.hyprland = {
    extraLuaFiles.desktop-autostart = ''
      hl.on("hyprland.start", function()
          hl.exec_cmd("uwsm app -- steam -silent")
          hl.exec_cmd("uwsm app -- gsr-ui")
      end)
    '';

    settings = {
      config.input.sensitivity = -0.1;

      # The frame that replaces the bar reserves no space, so the top gap has to
      # clear its 10 px like the other sides.
      config.general.gaps_out.top = lib.mkForce 16;

      monitor = [
        ({
          output = "HDMI-A-1"; mode = "3840x2160@240.00"; position = "0x1440";
          scale = "1.0"; vrr = 2;
        } // hdr)
        ({
          output = "DP-2"; mode = "3440x1440@164.90"; position = "0x0";
          vrr = 2;
        } // hdr)
        { output = "DP-3"; mode = "2560x720@60"; position = "0x3600"; scale = "1.0"; }
      ];

      # The XENEON EDGE's touch panel. It also registers a mouse of the same name,
      # and whichever Hyprland finds second gets the "-1". Without an output, a
      # touch goes to the focused monitor.
      device = [
        { name = "wch.cn-touchscreen"; output = "DP-3"; }
        { name = "wch.cn-touchscreen-1"; output = "DP-3"; }
      ];

      workspace_rule = [
        { workspace = "1"; monitor = "HDMI-A-1"; }
        # The Quickshell dashboard covers this strip; a window moved here still
        # gets all of it: a workspace rule beats general.gaps_*, so Quickshell's
        # runtime `hyprctl eval` cannot put the gaps back.
        { workspace = "2"; monitor = "DP-3"; gaps_in = 0; gaps_out = 0; no_rounding = true; }
        # gaps_in pads every window edge, so two neighbours sit 2 × gaps_in apart.
        { workspace = "3"; monitor = "DP-2"; gaps_in = 5; gaps_out = 10; }
        { workspace = "4"; monitor = "HDMI-A-1"; }
      ];

      window_rule = [
        # The XENEON EDGE (workspace 2) shows the Quickshell dashboard instead.
        { name = "discord-position"; match = { class = "^(discord|com[.]discord[.]libdiscord)$"; }; workspace = "3"; }
        { name = "tidal-position"; match = { class = "^(tidal-hifi|oxytide)$"; }; workspace = "special:music"; }
        { name = "steam-bigpicture"; match = { class = "^steam$"; title = "^Steam Big Picture Mode$"; }; monitor = "HDMI-A-1"; fullscreen = true; }
        { name = "steam-friends-float"; match = { class = "^steam$"; title = "^Friends List$"; }; float = true; size = "420 720"; }
      ];
    };
  };
}
