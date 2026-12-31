{ pkgs, tidaluna, oxytide, llm-agents, ... }:
let
  # tidal-hifi (TidaLuna) wrapped to pin Electron's safeStorage to
  # gnome-libsecret. Otherwise 'auto' picks a backend inconsistently under
  # Hyprland, luna-trust-store.enc cannot be decrypted and TidaLuna asks for
  # plugin permissions again on EVERY start. Requires an unlocked
  # gnome-keyring (see common/sddm.nix).
  tidal-hifi = pkgs.symlinkJoin {
    name = "tidal-hifi-gnome-libsecret";
    paths = [ tidaluna.packages.${pkgs.stdenv.hostPlatform.system}.default ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/tidal-hifi --add-flags "--password-store=gnome-libsecret"
    '';
  };

  # buildFHSEnv does not forward /etc/egl into the sandbox; also pin safeStorage
  # to gnome-libsecret so the sign-in survives a restart.
  claude-desktop = pkgs.symlinkJoin {
    name = "claude-desktop-gnome-libsecret";
    paths = [
      (llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.claude-desktop.overrideAttrs (old: {
        extraBwrapArgs = (old.extraBwrapArgs or [ ]) ++ [ "--symlink /.host-etc/egl /etc/egl" ];
      }))
    ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/claude-desktop --add-flags "--password-store=gnome-libsecret"
    '';
  };

  slack = pkgs.symlinkJoin {
    name = "slack-gnome-libsecret";
    paths = [ pkgs.slack ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/slack --add-flags "--password-store=gnome-libsecret"
      rm $out/share/applications/slack.desktop
      substitute ${pkgs.slack}/share/applications/slack.desktop $out/share/applications/slack.desktop \
        --replace-fail ${pkgs.slack}/bin/slack $out/bin/slack
    '';
  };
in
{
  imports = [ oxytide.nixosModules.default ];

  nixpkgs.config.allowUnfree = true;
  # CLI tools that have a home-manager module enabled in home/program-configs/
  # (tmux, kitty, fastfetch, hyfetch, ripgrep, eza, bat) live there as the
  # single source, not here.
  environment.systemPackages = with pkgs; [
    htop
    tidal-hifi
    claude-desktop
    pavucontrol
    grimblast
    usbutils
    mpv
    cowsay
    fluxcd
    kubectl
    kubelogin-oidc
    telegram-desktop
    slack
    fping
    gh
    ffmpeg
    nodejs
    pnpm
    s-tui
    gnumake
    gcc
    python3
    kdePackages.ark
    obsidian
    lm_sensors
    nvtop
    hyprpicker
    go
    wl-clipboard
    kind
    kubernetes-helm
    # Oxytide calls pactl and notify-send from PATH.
    pulseaudio
    libnotify
  ];

  programs.oxytide.enable = true;

  programs.vim = {
    enable = true;
    defaultEditor = true;
  };
  programs.kdeconnect.enable = true;
  programs.nix-ld.enable = true;
  programs.fish.enable = true;
  # Carapace handles completions (home/program-configs/shared/fish.nix).
  programs.fish.generateCompletions = false;
  programs.nano.enable = false;
  programs.git.enable = true;
}
