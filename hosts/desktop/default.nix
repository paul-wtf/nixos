{ pkgs, ... }:
{
  imports = [
    ../../common
    ./hardware-configuration.nix
    ./boot.nix
    ./nix.nix
    ./nvidia.nix
    ../../common/sddm.nix
    ./gaming.nix
    ./frameaverage.nix
    ./resolve-reencode.nix
    ./resolve-mcp.nix
    ./coolercontrol.nix
    ./lact.nix
    ./streamcontroller.nix
    ./tiny4linux.nix
    # ./horizon.nix  # github.com/horizon-rust/horizon returns 404 since 2026-12-04, release tarball unfetchable
    ./augustus.nix
    ./logitech.nix
    ./vr.nix
    ./xeneon-edge.nix
    ./gsr-web-overlay
    ./wireguard.nix
    ./backup.nix
  ];

  home-manager.users.paul.imports =
    [
      ./pipewire.nix
      ./rodecaster-volume-bridge.nix
      ./mangohud.nix
      ./hyprland-monitors.nix
      ./idle.nix
      ./clips-upload.nix
    ];

  environment.systemPackages = with pkgs; [
    davinci-resolve-studio
    qbittorrent
  ];

  programs.gpu-screen-recorder = {
    enable = true;
    ui.enable = true;
  };

  services.fwupd.enable = true;

  networking.hostName = "paul-desktop";

  # Minecraft (25565) for other NetBird peers only -- scoped to wt0 so the
  # server stays invisible on the LAN and from the internet.
  networking.firewall.interfaces.wt0.allowedTCPPorts = [ 25565 ];

  # The router's DHCP hands out public resolvers; ask the router itself.
  networking.networkmanager.settings."global-dns-domain-*".servers = "10.0.1.1";
  system.stateVersion = "26.05";
}
