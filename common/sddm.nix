{ lib, pkgs, catppuccin, palette, ... }:
let
  # The theme has no color options, so its Mocha values are rewritten.
  recolor = with palette.hex; {
    "f5e0dc" = dim;     # rosewater
    "f2cdcd" = dim;     # flamingo
    "f5c2e7" = dim;     # pink
    "cba6f7" = dim;     # mauve
    "f38ba8" = alert;   # red
    "eba0ac" = alert;   # maroon
    "fab387" = warn;    # peach
    "f9e2af" = warn;    # yellow
    "a6e3a1" = ok;      # green
    "94e2d5" = accent;  # teal
    "89dceb" = dim;     # sky
    "74c7ec" = dim;     # sapphire
    "89b4fa" = dim;     # blue
    "b4befe" = dim;     # lavender
    "cdd6f4" = fg;      # text
    "bac2de" = dim;     # subtext1
    "a6adc8" = dim;     # subtext0
    "9399b2" = dim;     # overlay2
    "7f849c" = base0D;  # overlay1
    "6c7086" = base0D;  # overlay0
    "585b70" = base0F;  # surface2
    "45475a" = line;    # surface1
    "313244" = surface; # surface0
    "1e1e2e" = bg;      # base
    "181825" = bg;      # mantle
    "11111b" = bg;      # crust
  };

  theme = (pkgs.catppuccin-sddm.override {
    flavor = "mocha";
    accent = "teal";
    font = "Noto Sans";
    fontSize = "9";
    background = "backgrounds/wall.png";
  }).overrideAttrs (old: {
    postInstall = (old.postInstall or "") + ''
      files=$(find $out/share/sddm/themes -name '*.qml' -o -name '*.conf' -o -name '*.svg')
      sed -i ${toString (lib.mapAttrsToList (mocha: color: "-e 's/#${mocha}/${color}/gI'") recolor)} $files
      if grep -iE '${lib.concatStringsSep "|" (lib.attrNames recolor)}' $files; then
        echo "Mocha colors left in the SDDM theme" >&2
        exit 1
      fi
    '';
  });
in
{
  imports = [ catppuccin.nixosModules.catppuccin ];

  # X11 greeter by default (reliable on NVIDIA); AMD-only hosts can override to
  # Wayland. Hyprland itself still starts as a Wayland session either way.
  services.xserver.enable = lib.mkDefault true;

  services.displayManager.sddm = {
    enable = true;
    package = pkgs.kdePackages.sddm;   # Qt6 - required by the Catppuccin theme
    theme = "catppuccin-mocha-teal";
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
    enable = true;
    flavor = "mocha";
    accent = "teal";
    sddm.enable = false;
    tty.enable = false;
  };

  # qtsvg puts Qt's SVG plugins into the system profile for the session; the
  # theme package does not propagate them there.
  environment.systemPackages = [ theme pkgs.kdePackages.qtsvg ];
}
