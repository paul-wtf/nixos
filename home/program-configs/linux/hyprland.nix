{ pkgs, ... }:
let
  # Quickshell's Theme.qml hardcodes the same literals in its hyprctl eval
  # payload -- keep them in sync.
  #
  # Stored as bare hex so the opaque and the translucent form of a colour cannot
  # drift apart: the glow gradient is the same sky/teal at 40% alpha.
  sky   = "89dceb";
  teal  = "94e2d5";
  crust = "11111b";
  surface = "45475a";

  rgb  = hex: "rgb(${hex})";
  rgba = hex: alpha: "rgba(${hex}${alpha})";

  screenshot = pkgs.writeShellApplication {
    name = "screenshot";
    runtimeInputs = with pkgs; [
      grimblast
      satty
      (tesseract.override { enableLanguages = [ "deu" "eng" ]; })
      wl-clipboard
      libnotify
    ];
    text = ''
      dir="$HOME/Pictures/Screenshots"
      mkdir -p "$dir"
      file="$dir/$(date +%Y-%m-%d_%H-%M-%S).png"

      grab() {
        tmp=$(mktemp --suffix .png)
        trap 'rm -f "$tmp"' EXIT
        grimblast -f save area "$tmp" >/dev/null
      }

      case "''${1:-}" in
        save)
          exec grimblast -f -n copysave area "$file"
          ;;
        edit)
          grab || exit 0
          satty --filename "$tmp" --output-filename "$file" --copy-command wl-copy --early-exit
          ;;
        ocr)
          grab || exit 0
          text=$(tesseract "$tmp" - -l deu+eng 2>/dev/null)
          if [ -z "''${text//[[:space:]]/}" ]; then
            notify-send -a screenshot "OCR" "No text recognised"
            exit 0
          fi
          printf '%s' "$text" | wl-copy
          notify-send -a screenshot "OCR: text copied" "''${text:0:200}"
          ;;
        *)
          echo "usage: screenshot {save|edit|ocr}" >&2
          exit 1
          ;;
      esac
    '';
  };

  rofi = pkgs.rofi.override {
    plugins = [
      (pkgs.rofi-calc.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [ ./rofi-calc-inline.patch ];
      }))
      pkgs.rofi-emoji
    ];
  };

  launcher = pkgs.writeShellApplication {
    name = "launcher";
    runtimeInputs = [ rofi pkgs.libqalculate pkgs.wl-clipboard ];
    text = ''
      exec rofi -show "''${1:-combi}" -modi combi,window,emoji -combi-modi drun,calc \
        -calc-inline -no-persist-history -calc-command "printf %s '{result}' | wl-copy" \
        -theme "$HOME/.config/rofi/launcher.rasi"
    '';
  };

  clip-pick = pkgs.writeShellApplication {
    name = "clip-pick";
    runtimeInputs = [ pkgs.cliphist rofi pkgs.wl-clipboard ];
    text = ''
      choice=$(cliphist list | rofi -dmenu -p "󰅇" -display-columns 2) || exit 0
      printf '%s' "$choice" | cliphist decode | wl-copy
    '';
  };
in
{
  # XWayland starts with an empty RESOURCE_MANAGER property because nothing in a
  # uwsm/Hyprland session runs xrdb (an X11 session's xinit would). Programs that
  # read the X resource database without a NULL check then crash: FurMark's
  # X11_GetMonitorDPI() passes XResourceManagerString()'s NULL straight into
  # XrmGetStringDatabase() -> strlen(NULL) -> SIGSEGV, so pressing "Run Test"
  # silently kills the benchmark process. Xft.dpi 96 is what toolkits already
  # assume when the resource is unset, so this only fills the database.
  xresources.properties = {
    "Xft.dpi" = 96;
  };

  wayland.windowManager.hyprland = {
    enable = true;

    package = null;
    portalPackage = null;

    # Session management is done by uwsm; the HM integration (default true) fires
    # `systemctl --user stop hyprland-session.target` on start, which since an HM
    # update tears down the entire uwsm session (incl. compositor) via
    # PropagatesStopTo=graphical-session.target -> Hyprland exits ~2s after login.
    systemd.enable = false;

    # Hyprland 0.57 no longer reads the hyprlang .conf format.
    configType = "lua";

    # NOTE: Session env lives in ~/.config/uwsm/env-hyprland (see below).
    # An hl.env block would only inherit to direct exec_cmd children, not to
    # `uwsm app` scopes or D-Bus services. UWSM loads the uwsm env file into the
    # systemd user environment before the compositor -> all inherit consistently.

    extraLuaFiles = {
      binds = ./hypr/binds.lua;
      animations = ./hypr/animations.lua;

      # Autostart lives here rather than in a plain .lua file because it needs
      # store paths interpolated.
      autostart = ''
        hl.on("hyprland.start", function()
            -- UWSM readiness: signals to wayland-wm@hyprland.service that the
            -- compositor is up. Exports WAYLAND_DISPLAY/DISPLAY into the systemd
            -- user and D-Bus environment and activates graphical-session.target.
            -- MUST run first, otherwise the session unit hangs in the activating
            -- timeout.
            hl.exec_cmd("uwsm finalize")

            -- Load ~/.Xresources into XWayland's RESOURCE_MANAGER (see the
            -- xresources block above for why). Home Manager only merges it in its
            -- activation script and via xsession.profileExtra, and neither runs on
            -- a uwsm login -- so without this the property is empty after every
            -- reboot. Connecting also starts XWayland if it is still lazy.
            hl.exec_cmd("${pkgs.xrdb}/bin/xrdb -merge $HOME/.Xresources")

            -- GUI apps via `uwsm app --`: they land in their own systemd scopes
            -- (app.slice) instead of as children of the compositor -> clean
            -- stopping at session end, own cgroup/OOM limits, correct placement
            -- in the session tree.
            hl.exec_cmd("uwsm app -- quickshell")
            hl.exec_cmd("uwsm app -- discord-phoenix")

            -- Tidal (Electron/Chromium) prefers PulseAudio but falls back to ALSA
            -- if it gets no connection to pipewire-pulse at startup.
            -- pipewire-pulse.service is socket-activated (Type=simple): the socket
            -- is there early, but the service only starts COLD on the first client
            -- connect. At boot, Tidal's connect triggers this cold start, whose
            -- latency runs into Chromium's Pulse handshake timeout -> ALSA
            -- fallback. Depending on backend, Tidal registers with WirePlumber
            -- under a different identity (pulse=Chromium, alsa=PipeWire ALSA
            -- [tidal-hifi]), which makes the target set in pavucontrol / via the
            -- pulse.rules get lost after a restart.
            -- Fix: explicitly warm-start pipewire-pulse BEFORE Tidal (systemctl
            -- start blocks until active) so that Tidal deterministically goes via
            -- PulseAudio and the pulse.rules rule (see hosts/desktop/pipewire.nix)
            -- takes effect.
            hl.exec_cmd("systemctl --user start pipewire-pulse.service; uwsm app -- tidal-hifi")

            -- Quickshell's Theme.qml sets the image that belongs to the theme.
            hl.exec_cmd("uwsm app -- awww-daemon")
            hl.exec_cmd("uwsm app -- steam -silent")
            hl.exec_cmd("uwsm app -- gsr-ui")
            hl.exec_cmd("uwsm app -- Telegram -startintray")
        end)
      '';
    };

    settings = {
      # Each attribute renders as an hl.<name>(...) call; list values render one
      # call per element.
      config = {
        general = {
          gaps_in = 5;
          # Defaults = zen variant (quickshell Theme.qml couples at runtime on
          # theme switch via `hyprctl eval`: zen -> these values,
          # mocha/liquidglass -> 10 / sky..teal 45deg / 10)
          gaps_out = { top = 12; right = 22; bottom = 22; left = 22; };
          border_size = 2;
          col = {
            active_border = rgb teal;
            inactive_border = rgba surface "aa";
          };
          resize_on_border = false;
          allow_tearing = false;
          layout = "dwindle";
        };

        decoration = {
          rounding = 12;
          rounding_power = 2;
          active_opacity = 1.0;
          inactive_opacity = 1.0;
          shadow = { enabled = true; range = 4; render_power = 3; color = rgba crust "ee"; };
          blur = { enabled = true; size = 6; passes = 2; vibrancy = 0.1696; new_optimizations = true; };
          motion_blur = { enabled = true; samples = 7; };
          # The look lives entirely here; Theme.qml only toggles enabled (zen ->
          # false, mocha/liquidglass -> true). Inactive windows transparent ->
          # focus indicator.
          glow = {
            enabled = false;
            range = 10;
            render_power = 3;
            color = { colors = [ (rgba sky "66") (rgba teal "66") ]; angle = 45; };
            color_inactive = rgba "000000" "00";
          };
        };

        dwindle = { preserve_split = true; };
        master = { new_status = "master"; };

        # Native scrolling layout (since Hyprland 0.51, usable here via toggle
        # SUPER+TAB).
        scrolling = {
          column_width = 0.5;                                # default width of new columns (0.1-1.0)
          focus_fit_method = 1;                              # fit the focused column instead of centering (0=center, 1=fit)
          explicit_column_widths = "0.333, 0.5, 0.667, 1.0"; # presets that colresize +conf/-conf cycles through
          # direction = "right";                             # direction in which new columns grow (left/right/down/up)
        };

        # A display switched off by anything (hl.dsp.dpms can only toggle, so it
        # is easy to end up with one dark panel) comes back on input instead of
        # needing a working dispatcher.
        misc = {
          force_default_wallpaper = -1;
          disable_hyprland_logo = false;
          mouse_move_enables_dpms = true;
          key_press_enables_dpms = true;
          enable_swallow = true;
          swallow_regex = "^kitty$";
          # Matched against the terminal's title: a kitty running nvim or Claude
          # starts viewers while working and must stay visible.
          # Hyprland full-matches this against the whole title.
          swallow_exception_regex = ".*(nvim|[Cc]laude).*";
        };

        render = {
          # use_shader_blur_blend = true;
          direct_scanout = false;
          cm_sdr_eotf = "gamma22";
          cm_auto_hdr = 0;
        };

        # The default (2) only holds VRR for content-type "game", which Proton
        # games don't set; mouse movement then pushes the panel to 240 Hz.
        cursor = {
          no_break_fs_vrr = 1;
        };

        input = {
          kb_layout = "de";
          numlock_by_default = true;
          repeat_rate = 35;
          repeat_delay = 300;
          accel_profile = "flat";
          follow_mouse = 1;
          sensitivity = -0.1;
          touchpad = {
            natural_scroll = true;
            scroll_factor = 0.2;
          };
        };

        xwayland = { enabled = true; force_zero_scaling = true; };

        binds = { workspace_back_and_forth = true; };
      };

      gesture = [ { fingers = 3; direction = "horizontal"; action = "workspace"; } ];

      device = [ { name = "epic-mouse-v1"; sensitivity = -0.5; } ];

      layer_rule = [
        { name = "quickshell-blur"; match = { namespace = "quickshell"; }; blur = true; ignore_alpha = 0.05; }
        { name = "rofi-blur"; match = { namespace = "rofi"; }; blur = true; ignore_alpha = 0.05; }
      ];

      window_rule = [
        { name = "suppress-maximize-events"; match = { class = ".*"; }; suppress_event = "maximize"; }
        # Controller-only gaming produces no input, so hypridle would blank a running game.
        { name = "idle-inhibit-fullscreen"; match = { class = ".*"; }; idle_inhibit = "fullscreen"; }
        { name = "fix-xwayland-drags"; match = { class = "^$"; title = "^$"; xwayland = true; float = true; fullscreen = false; pin = false; }; no_focus = true; }
        { name = "move-hyprland-run"; match = { class = "hyprland-run"; }; move = "20 monitor_h-120"; float = true; }
        # The XENEON EDGE (workspace 2) shows the Quickshell dashboard instead.
        { name = "discord-position"; match = { class = "^(discord|com[.]discord[.]libdiscord)$"; }; workspace = "3"; }
        { name = "tidal-position"; match = { class = "^tidal-hifi$"; }; workspace = "4"; }
        { name = "steam-bigpicture"; match = { class = "^steam$"; title = "^Steam Big Picture Mode$"; }; monitor = "HDMI-A-1"; fullscreen = true; }
        # Class prefix follows CHROME_WRAPPER, so it is brave-origin now; the optional
        # group keeps the rule working if we ever go back to the regular Brave build.
        { name = "bitwarden-extension"; match = { class = "^brave(-origin)?-nngceckbapebfimnlniiiahkandclblb-Default$"; }; float = true; }
        { name = "thunar-file-operation-float"; match = { class = "^thunar$"; title = "^File Operation Progress$"; }; float = true; size = "600 300"; center = true; }
        { name = "pavucontrol-float"; match = { class = "^org[.]pulseaudio[.]pavucontrol$"; }; float = true; size = "900 600"; center = true; }
        { name = "portal-file-chooser"; match = { class = "^xdg-desktop-portal-gtk$"; }; float = true; size = "1100 700"; center = true; }
        { name = "file-dialog-float"; match = { title = "^(Open File|Open Files|Open Folder|Save File|Save As|Select a File|Choose Files?)$"; }; float = true; size = "1100 700"; center = true; }
        { name = "steam-friends-float"; match = { class = "^steam$"; title = "^Friends List$"; }; float = true; size = "420 720"; }
        {
          name = "picture-in-picture";
          match = { title = "^Picture[- ]in[- ][Pp]icture$"; };
          float = true;
          pin = true;
          keep_aspect_ratio = true;
          size = "640 360";
          move = [ "(monitor_w-window_w-30)" "(monitor_h-window_h-30)" ];
        }
      ];
    };
  };

  # UWSM session environment: sourced BEFORE the compositor and loaded into the
  # systemd user + D-Bus activation environment. Thus reaches the compositor
  # itself, all `uwsm app` scopes and D-Bus-activated services (in contrast to an
  # hl.env block, which only reaches direct children). Single source of truth.
  xdg.configFile."uwsm/env-hyprland".text = ''
    export XCURSOR_SIZE=24
    export XCURSOR_THEME=catppuccin-mocha-dark-cursors
    export HYPRCURSOR_SIZE=24
    export QT_QPA_PLATFORMTHEME=qt6ct
    export QT_STYLE_OVERRIDE=kvantum
  '';

  services.hyprpolkitagent.enable = true;

  services.cliphist.enable = true;
  services.wl-clip-persist.enable = true;

  home.packages = with pkgs; [ rofi launcher quickshell jq cava awww playerctl screenshot clip-pick ];
}
