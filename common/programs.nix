{ pkgs, lib, tidaluna, gsr-ui-nix, llm-agents, ... }:
let
  gsr = gsr-ui-nix.packages.${pkgs.stdenv.hostPlatform.system};
  # gsr-ui-nix builds upstream HEAD; the video tools added in gsr-ui 2.0 need these, the flake does not list them yet.
  gsr-ui = gsr.gpu-screen-recorder-ui.overrideAttrs (old: {
    buildInputs = old.buildInputs ++ [ pkgs.ffmpeg pkgs.libva pkgs.libglvnd ];
  });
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

  # buildFHSEnv does not forward /etc/egl into the sandbox. Without it NVIDIA's
  # EGL finds no Wayland platform and glvnd falls back to Mesa's llvmpipe,
  # which is what Minecraft 26.3+ gets now that it opens its window via SDL/EGL.
  labymod-launcher = pkgs.labymod-launcher.overrideAttrs (old: {
    extraBwrapArgs = (old.extraBwrapArgs or [ ]) ++ [ "--symlink /.host-etc/egl /etc/egl" ];
  });

  # Same /etc/egl gap as labymod-launcher.
  lunar-client = pkgs.lunar-client.overrideAttrs (old: {
    extraBwrapArgs = (old.extraBwrapArgs or [ ]) ++ [ "--symlink /.host-etc/egl /etc/egl" ];
  });

  # NVIDIA's EGL attaches explicit sync to the GTK window's wl_surface, then
  # GTK commits an SHM buffer there without an acquire timeline and the
  # compositor kills the client (Error 71). WEBKIT_DISABLE_DMABUF_RENDERER
  # avoids that only by dropping to CPU rendering, which breaks 3D transforms.
  noriskclient-launcher = pkgs.symlinkJoin {
    name = "noriskclient-launcher-no-explicit-sync";
    paths = [ pkgs.noriskclient-launcher ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/noriskclient-launcher-v3 --set __NV_DISABLE_EXPLICIT_SYNC 1
    '';
  };

  # Same /etc/egl gap as labymod-launcher, and the same safeStorage pin as
  # tidal-hifi so the sign-in survives a restart.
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
  nixpkgs.config.allowUnfree = true;
  # CLI tools that have a home-manager module enabled in home/program-configs/
  # (tmux, kitty, alacritty, fastfetch, hyfetch, ripgrep, eza, bat) live there
  # as the single source, not here. vim stays system-wide on purpose:
  # environment.variables.EDITOR = "vim" and root sessions need it too.
  environment.systemPackages = with pkgs; [
    vim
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
    (prismlauncher.override {
      jdks = [
        # gtkSupport pulls in gtk2, which nixpkgs marks broken; Minecraft never uses AWT's GTK look and feel
        (zulu8.override { gtkSupport = false; })
        zulu17
        zulu21
        zulu25
      ];
    })
    telegram-desktop
    slack
    davinci-resolve-studio
    fping
    gh
    ffmpeg
    teamspeak6-client
    nodejs
    pnpm
    s-tui
    goverlay
    labymod-launcher
    gnumake
    gcc
    python3
    kdePackages.ark
    noriskclient-launcher
    obsidian
    lm_sensors
    nvtopPackages.full
    furmark
    hyprpicker
    go
    wl-clipboard
    kind
    kubernetes-helm
    lunar-client
    qbittorrent
    goland
  ];
  programs.kdeconnect.enable = true;

  # The NoRisk launcher downloads its own generic Zulu JDK to
  # ~/.local/share/noriskclientv3/meta/java/ and starts the client with it.
  # Without nix-ld the binary lacks the dynamic linker under /lib64
  # ("Could not start dynamically linked executable").
  programs.nix-ld.enable = true;

  programs.fish.enable                = true;
  programs.nano.enable                = false;
  # gpu-screen-recorder + ShadowPlay-style overlay UI. The module itself is
  # the upstream nixos one (it grew ui.* options, which collided with the
  # gsr-ui-nix module -> that module is no longer imported in flake.nix).
  # All three packages still come from the gsr-ui-nix flake because its
  # recorder is newer than the one in nixpkgs; the flake packages take the
  # same override arguments the upstream module passes in.
  # ui.enable sets up the security wrapper for gsr-global-hotkeys
  # (cap_setuid+ep); the overlay itself is started from hyprland.nix.
  programs.gpu-screen-recorder = {
    package         = gsr.gpu-screen-recorder;
    enable          = true;
    ui.enable       = true;
    ui.package      = gsr-ui;
    ui.notifPackage = gsr.gpu-screen-recorder-notification;
  };
  # gsr-ui-nix wraps every binary in a GApps shell script, which the
  # security-wrapper integrity check rejects; point at the ELF behind it.
  security.wrappers."gsr-global-hotkeys".source = lib.mkForce
    "${gsr-ui}/bin/.gsr-global-hotkeys-wrapped";
  programs.git = {
    enable = true;
    lfs.enable = true;
    config.user = {
      name = "Paul Reitmayer";
      email = "paul.reitmayer@pm.me";
      # The OpenPGP signing subkey, pinned with "!" so gpg does not pick the
      # other signing subkey on its own. Its public half is on GitHub with the
      # rest of A86663FE8C6B0713; its secret half has to be imported into each
      # machine's keyring by hand (gpg --import of a subkey export) -- Nix
      # cannot carry a secret key.
      signingKey = "1BDC71D099F85D10!";
    };
    # OpenPGP through gpg-agent, which home/program-configs/linux/gpg-agent.nix
    # runs; the SSH signing this replaced lived in ~/.ssh/id_ed25519.
    config.gpg.format = "openpgp";
    config.commit.gpgsign = "true";
    config.tag.gpgsign = "true";
  };
}
