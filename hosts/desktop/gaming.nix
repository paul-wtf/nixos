{ pkgs, lib, ... }:
let
  # AMD X3D CCD switcher (cache vs. frequency CCD). gamemode calls this via
  # sudo on game start/end; root is required for the sysfs write access.
  x3d-mode = pkgs.writeShellScriptBin "x3d-mode" ''
    set -eu
    mode="''${1:-}"
    case "$mode" in
      cache|frequency) ;;
      *) echo "Usage: x3d-mode <cache|frequency>" >&2; exit 1 ;;
    esac
    found=0
    for f in /sys/bus/platform/drivers/amd_x3d_vcache/*/amd_x3d_mode; do
      [ -e "$f" ] || continue
      printf '%s' "$mode" > "$f"
      found=1
    done
    [ "$found" -eq 1 ] || { echo "x3d-mode: no amd_x3d_vcache device found" >&2; exit 1; }
  '';

  # amd-pstate-epp forces EPP to "performance" with the performance governor
  # and keeps it when gamemode switches back to powersave.
  restore-epp = pkgs.writeShellScriptBin "restore-epp" ''
    set -eu
    for f in /sys/devices/system/cpu/cpu*/cpufreq/energy_performance_preference; do
      printf 'balance_performance' > "$f"
    done
  '';

  proton-cachyos-release = lib.importJSON ./proton-cachyos.json;

  proton-cachyos = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "proton-cachyos";
    inherit (proton-cachyos-release) version;

    src = pkgs.fetchzip {
      url = "https://github.com/CachyOS/proton-cachyos/releases/download/cachyos-${finalAttrs.version}/proton-cachyos-${finalAttrs.version}-x86_64.tar.xz";
      inherit (proton-cachyos-release) hash;
    };

    dontUnpack = true;
    dontConfigure = true;
    dontBuild = true;

    outputs = [ "out" "steamcompattool" ];

    installPhase = ''
      runHook preInstall
      echo "Use programs.steam.extraCompatPackages instead." > $out
      mkdir $steamcompattool
      ln -s $src/* $steamcompattool
      rm $steamcompattool/compatibilitytool.vdf
      cp $src/compatibilitytool.vdf $steamcompattool
      runHook postInstall
    '';

    # Steam keys per-game tool choices by the internal name, so a version-free
    # name keeps them across updates.
    preFixup = ''
      substituteInPlace "$steamcompattool/compatibilitytool.vdf" \
        --replace-fail "proton-cachyos-${finalAttrs.version}-x86_64" "proton-cachyos"
    '';
  });

  # buildFHSEnv does not forward /etc/egl into the sandbox. Without it NVIDIA's
  # EGL finds no Wayland platform and glvnd falls back to Mesa's llvmpipe,
  # which is what Minecraft 26.3+ gets now that it opens its window via SDL/EGL.
  labymod-launcher = pkgs.labymod-launcher.overrideAttrs (old: {
    extraBwrapArgs = (old.extraBwrapArgs or [ ]) ++ [ "--symlink /.host-etc/egl /etc/egl" ];
  });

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
in
{
  # ── Steam + Proton env (from Arch steam-env.conf — Steam only, not global) ──
  programs.steam = {
    enable = true;
    extraCompatPackages = [ pkgs.proton-ge-bin proton-cachyos ];
    package = pkgs.steam.override {
      # gamescope/gamemoderun/mangohud also available inside the Steam FHS
      extraPkgs = ps: with ps; [ mangohud gamescope gamemode ];
      extraEnv = {
        MANGOHUD = "1";                          # HUD in all Vulkan games
        PULSE_LATENCY_MSEC = "60";               # avoid Wine audio crackling
        PROTON_ENABLE_WAYLAND = "1";             # native Wayland (Hyprland)
        PROTON_ENABLE_HDR = "1";
        DXVK_HDR = "1";
        PROTON_DLSS_UPGRADE = "1";               # auto-upgrade DLSS DLLs
        PROTON_DLSS_INDICATOR = "1";
        PROTON_ENABLE_NVAPI = "1";
        PROTON_ENABLE_NGX_UPDATER = "1";
        # PROTON_NVIDIA_LIBS (PhysX/CUDA in the prefix) is disabled: it makes
        # proton look for NVAPI under files/lib/wine/nvidia-libs/nvapi, which
        # GE-Proton does not ship (its dxvk-nvapi DLLs live in files/lib/wine/nvapi).
        # Result was a FileNotFoundError during prefix setup on every game start.
        PROTON_LOCAL_SHADER_CACHE = "1";
        PROTON_USE_NTSYNC = "1";                 # ntsync instead of fsync (/dev/ntsync)
        VKD3D_CONFIG = "descriptor_heap";        # Xid 109 hangs with Wayland+HDR (vkd3d-proton #3327)
        __GL_SHADER_DISK_CACHE_SKIP_CLEANUP = "1";
      };
    };
  };

  # ── GTA V Enhanced Online under Proton ──
  # Per github.com/WerIstLuka/GTAOnlineLinux: blackholing these BattlEye hosts
  # is what lets the game into Online. The other two steps of that guide cannot
  # live here -- x64/data/startup.meta sits in the Steam library, and the
  # PROTON_BATTLEYE_RUNTIME path is a per-game launch option.
  networking.hosts."0.0.0.0" = [
    "test-s1.battleye.com"
    "paradiseenhanced-s1.battleye.com"
  ];

  # ── gamescope (HDR/adaptive-sync wrapper) ──
  programs.gamescope = {
    enable = true;
    capSysNice = true;   # real-time priority
  };

  # ── gamemode + X3D CCD switch ──
  programs.gamemode = {
    enable = true;
    enableRenice = false;
    settings = {
      general = {
        renice = 0;
        # Nothing on this Hyprland session owns org.freedesktop.ScreenSaver.
        inhibit_screensaver = 0;
      };
      cpu = {
        # 9950X3D: do not park cores, pin the game to cores.
        park_cores = "no";
        pin_cores = "yes";
      };
      custom = {
        # Prefer the cache CCD while gaming, afterwards back to the frequency CCD.
        start = "/run/wrappers/bin/sudo ${x3d-mode}/bin/x3d-mode cache";
        end = [
          "/run/wrappers/bin/sudo ${x3d-mode}/bin/x3d-mode frequency"
          "/run/wrappers/bin/sudo ${restore-epp}/bin/restore-epp"
        ];
      };
    };
  };

  # gamemode's polkit rule grants cpugovctl & co. only to this group.
  users.users.paul.extraGroups = [ "gamemode" ];

  # gamemoded runs as the user -> NOPASSWD sudo ONLY for these sysfs writes.
  security.sudo.extraRules = [{
    users = [ "paul" ];
    commands = [
      { command = "${x3d-mode}/bin/x3d-mode"; options = [ "NOPASSWD" ]; }
      { command = "${restore-epp}/bin/restore-epp"; options = [ "NOPASSWD" ]; }
    ];
  }];

  # ── zram (orders of magnitude faster than disk swap) + swap tuning ──
  zramSwap.enable = true;   # defaults: zstd, 50% of RAM
  boot.kernel.sysctl = {
    "vm.swappiness" = 180;
    "vm.watermark_boost_factor" = 0;
    "vm.watermark_scale_factor" = 125;
    "vm.page-cluster" = 0;
  };

  # ── Tools ──
  environment.systemPackages = with pkgs; [
    mangohud
    goverlay
    furmark
    umu-launcher
    x3d-mode
    vulkan-tools
    wineWow64Packages.stable
    winetricks
    zenity
    (prismlauncher.override {
      jdks = [
        # gtkSupport pulls in gtk2, which nixpkgs marks broken; Minecraft never uses AWT's GTK look and feel
        (zulu8.override { gtkSupport = false; })
        zulu17
        zulu21
        zulu25
      ];
    })
    labymod-launcher
    noriskclient-launcher
    lunar-client
  ];
}
