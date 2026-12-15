{ pkgs, rodecaster-volume-bridge, ... }:
let
  bridge = pkgs.python3Packages.buildPythonApplication {
    pname = "rodecaster-volume-bridge";
    version = "0.1.0";
    src = rodecaster-volume-bridge;
    pyproject = true;
    build-system = with pkgs.python3Packages; [ setuptools wheel ];
    dependencies = with pkgs.python3Packages; [
      mido
      python-rtmidi
      websockets
      tomli-w
      dbus-fast
    ];
    # The suite needs MIDI hardware and a D-Bus session bus, neither of which
    # exists in the build sandbox.
    doCheck = false;
  };
in
{
  home.packages = [
    bridge              # makes `rodecaster-volume-bridge --learn` available in the terminal
    pkgs.alsa-utils     # aseqdump feeds the RØDECaster channels into the Quickshell OSD
  ];

  systemd.user.services.rodecaster-volume-bridge = {
    Unit = {
      Description = "RodeCaster MIDI Volume Bridge";
      # Which player is driven lives in the runtime config TOML, not here:
      # target = "tidal" (websocket to the TidaLuna plugin, needs a [tidal]
      # ws_url) or target = "spotify" (MPRIS on the session bus).
      After = [ "sound.target" "dbus.socket" ];
      # Never give up when the RØDECaster powers on late or after a USB reset.
      StartLimitIntervalSec = 0;
    };
    Service = {
      ExecStart = "${bridge}/bin/rodecaster-volume-bridge";
      Restart = "on-failure";
      RestartSec = 5;
      RestartSteps = 5;
      RestartMaxDelaySec = 30;
    };
    Install = {
      WantedBy = [ "default.target" ];
    };
  };
}
