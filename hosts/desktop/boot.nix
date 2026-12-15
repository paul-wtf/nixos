{ pkgs, ... }:
{
  boot.loader.systemd-boot.enable = true;
  boot.loader.systemd-boot.configurationLimit = 10;
  boot.loader.efi.canTouchEfiVariables = true;

  boot.kernelPackages = pkgs.linuxPackages_zen;

  # USB audio DAC/interface and receiver drop out under USB autosuspend.
  boot.kernelParams = [ "usbcore.autosuspend=-1" ];

  fileSystems."/".options = [ "compress=zstd" "noatime" ];
  fileSystems."/nix".options = [ "compress=zstd" "noatime" ];
  fileSystems."/var/log".options = [ "compress=zstd" "noatime" ];
  fileSystems."/home".options = [ "compress=zstd" "noatime" ];

  services.btrfs.autoScrub.enable = true;
  services.fstrim.enable = true;
}
