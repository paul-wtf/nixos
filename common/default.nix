{ ... }:
{
  imports = [
    ./locale.nix
    ./users.nix
    ./audio.nix
    ./programs.nix
    ./desktop.nix
    ./libinput.nix
    ./nix.nix
    ./fonts.nix
    ./sensors.nix
    ./hyprlock.nix
    ./brave-policies.nix
    ./sudo.nix
    ./virtualisation.nix
    ./netbird.nix
  ];

  networking.networkmanager.enable = true;

  # A crashed game leaves a dump of about 500 MB.
  systemd.coredump.settings.Coredump.MaxUse = "1G";

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };
}
