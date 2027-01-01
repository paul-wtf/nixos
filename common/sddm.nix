{ lib, pkgs, catppuccin, ... }:
{
  imports = [ catppuccin.nixosModules.catppuccin ];

  # X11 greeter by default (reliable on NVIDIA); AMD-only hosts can override to
  # Wayland. Hyprland itself still starts as a Wayland session either way.
  services.xserver.enable = lib.mkDefault true;

  services.displayManager.sddm = {
    enable = true;
    package = pkgs.kdePackages.sddm;   # Qt6 - required by the Catppuccin theme
  };
  services.displayManager.defaultSession = "hyprland-uwsm";

  # gnome-keyring as secret service (org.freedesktop.secrets), unlocked
  # automatically with the login password at login. The Electron apps started
  # with --password-store=gnome-libsecret (common/programs.nix) need this to
  # keep their sign-in.
  services.gnome.gnome-keyring.enable = true;
  security.pam.services.sddm.enableGnomeKeyring = true;

  # gnome-keyring by default also enables gcr-ssh-agent. Under Hyprland,
  # however, it has no working passphrase prompt (no gnome-shell/gcr-prompter),
  # so every SSH signature hangs (git clone/push blocks at "Cloning into...").
  # The secret service (org.freedesktop.secrets) for tidal stays active - only
  # the SSH part is disabled. The SSH agent is gpg-agent, run by home-manager
  # (services.gpg-agent) in home/program-configs/linux/gpg-agent.nix.
  services.gnome.gcr-ssh-agent.enable = false;

  catppuccin = {
    # Global toggle; without it the module ignores sddm.enable.
    enable = true;
    flavor = "mocha";
    accent = "teal";
    sddm.enable = true;
    tty.enable = false;
  };
}
