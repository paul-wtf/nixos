{ pkgs, ... }:
let
  # hl.dsp.dpms only toggles; wlopm takes an absolute state.
  wlopm = "${pkgs.wlopm}/bin/wlopm";

  # Every DPMS wake drops the XENEON EDGE's horizontal position (xeneon-edge.nix).
  screensOn = "${wlopm} --on '*'; systemctl --user --no-block restart xeneon-edge-position";
in
{
  # Screens off and lock only: the desktop is never suspended on idle.
  services.hypridle = {
    enable = true;
    settings = {
      general = {
        lock_cmd = "pidof hyprlock || hyprlock";
        before_sleep_cmd = "loginctl lock-session";
        after_sleep_cmd = screensOn;
      };

      listener = [
        {
          timeout = 600;
          on-timeout = "${wlopm} --off '*'";
          on-resume = screensOn;
        }
        {
          timeout = 900;
          on-timeout = "loginctl lock-session";
        }
      ];
    };
  };
}
