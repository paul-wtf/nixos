{ pkgs, ... }:
let
  # `hyprctl dispatch dpms on|off` is gone with the Lua config manager, and its
  # replacement hl.dsp.dpms only ever toggles -- it ignores the state argument,
  # so a resume could just as well switch the panel off. wlopm drives the
  # wlr-output-power protocol and takes an absolute state.
  wlopm = "${pkgs.wlopm}/bin/wlopm";
  brightnessctl = "${pkgs.brightnessctl}/bin/brightnessctl";

  # Save current brightness first, then only dim when above 10% so idling never
  # brightens a manually dimmed screen.
  dimScreen = pkgs.writeShellScript "laptop-dim-screen" ''
    ${brightnessctl} -s >/dev/null 2>&1 || exit 0
    cur=$(${brightnessctl} -m | ${pkgs.coreutils}/bin/cut -d, -f4 | ${pkgs.coreutils}/bin/tr -d '%')
    if [ "''${cur:-0}" -gt 10 ]; then
      ${brightnessctl} set 10% >/dev/null 2>&1 || true
    fi
  '';
in
{
  services.hypridle = {
    enable = true;
    settings = {
      general = {
        lock_cmd = "pidof hyprlock || hyprlock";
        before_sleep_cmd = "loginctl lock-session";
        after_sleep_cmd = "${wlopm} --on '*'";
        # Wait until hyprlock is drawn before letting systemd suspend.
        inhibit_sleep = 3;
      };

      listener = [
        {
          timeout = 180;
          on-timeout = "${brightnessctl} -sd '*::kbd_backlight' set 0 2>/dev/null || true";
          on-resume = "${brightnessctl} -rd '*::kbd_backlight' 2>/dev/null || true";
        }
        {
          timeout = 300;
          on-timeout = "${dimScreen}";
          on-resume = "${brightnessctl} -r 2>/dev/null || true";
        }
        {
          timeout = 600;
          on-timeout = "loginctl lock-session";
        }
        {
          timeout = 630;
          on-timeout = "${wlopm} --off '*'";
          on-resume = "${wlopm} --on '*'";
        }
        {
          timeout = 1800;
          on-timeout = "systemctl suspend-then-hibernate";
        }
      ];
    };
  };
}
