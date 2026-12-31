{ pkgs, ... }:
{
  boot.loader.systemd-boot.enable = true;
  boot.loader.systemd-boot.configurationLimit = 10;
  # The editor lets anyone at the keyboard append init=/bin/sh and get a root shell.
  boot.loader.systemd-boot.editor = false;
  boot.loader.efi.canTouchEfiVariables = true;
  # Holding space during boot still brings up the menu.
  boot.loader.timeout = 0;
  boot.loader.systemd-boot.memtest86.enable = true;

  boot.kernelPackages = pkgs.linuxPackages_zen;

  # The default (16) only allows sync; a hang needs the task dump and the OOM kill too.
  boot.kernel.sysctl."kernel.sysrq" = 1;

  # USB audio DAC/interface and receiver drop out under USB autosuspend.
  boot.kernelParams = [ "usbcore.autosuspend=-1" ];

  fileSystems."/".options = [ "compress=zstd" "noatime" ];
  fileSystems."/nix".options = [ "compress=zstd" "noatime" ];
  fileSystems."/var/log".options = [ "compress=zstd" "noatime" ];
  fileSystems."/home".options = [ "compress=zstd" "noatime" ];

  services.btrfs.autoScrub.enable = true;
  services.fstrim.enable = true;
}
