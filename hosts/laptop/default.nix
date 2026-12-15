{ ... }:
{
  imports = [
    ../../common
    ../../common/sddm.nix
    ./hardware-configuration.nix
    ./disko.nix
    ./boot.nix
    ./power.nix
  ];

  home-manager.users.paul.imports = [ ./hyprland-monitors.nix ./idle.nix ];

  # AMD-only hardware: run SDDM on Wayland without pulling Xorg.
  services.xserver.enable = false;
  services.displayManager.sddm.wayland.enable = true;

  hardware.bluetooth.enable = true;
  services.fwupd.enable = true;
  services.btrfs.autoScrub.enable = true;
  services.fstrim.enable = true;
  zramSwap.enable = true;

  networking.hostName = "paul-laptop";
  system.stateVersion = "26.05";
}
