{ pkgs, ... }:
{
  # RAPL energy_uj has been root-only since Platypus; expose it only to wheel
  # for the Quickshell CPU power display.
  services.udev.extraRules = ''
    SUBSYSTEM=="powercap", ACTION=="add", TEST=="/sys%p/energy_uj", RUN+="${pkgs.coreutils}/bin/chgrp wheel /sys%p/energy_uj", RUN+="${pkgs.coreutils}/bin/chmod 0640 /sys%p/energy_uj"
  '';
}
