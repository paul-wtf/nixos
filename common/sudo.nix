{ pkgs, palette, ... }:
let
  askpassLayout = ''
    window {
        width:            520px;
    }

    mainbox {
        children:         [ message, inputbar, footer ];
    }

    message {
        padding:          16px 22px 14px 22px;
        border:           0px 0px 1px 0px;
        border-color:     @line;
    }

    textbox {
        text-color:       @fg;
        font:             "JetBrainsMono Nerd Font 11";
        markup:           true;
    }

    inputbar {
        children:         [ textbox-lock, entry ];
        padding:          16px 22px;
        spacing:          14px;
        border:           0px;
    }

    textbox-lock {
        str:              "󰌾";
        expand:           false;
        font:             "JetBrainsMono Nerd Font 16";
        text-color:       @accent;
        vertical-align:   0.5;
    }

    entry {
        font:             "JetBrainsMono Nerd Font 14";
        placeholder:      "Password …";
    }

    footer {
        orientation:      horizontal;
        expand:           false;
        children:         [ textbox-caller, textbox-hint ];
        padding:          10px 16px;
        spacing:          12px;
        background-color: @footer-bg;
        border:           1px 0px 0px 0px;
        border-color:     @line;
    }

    textbox-caller {
        str:              "sudo";
        expand:           false;
        font:             "JetBrainsMono Nerd Font 10";
        text-color:       @fg-muted;
        vertical-align:   0.5;
    }

    textbox-hint {
        str:              "Esc Cancel   ↵ Authenticate";
        font:             "JetBrainsMono Nerd Font 10";
        text-color:       @fg-muted;
        horizontal-align: 1;
        vertical-align:   0.5;
    }
  '';

  rofiTheme = pkgs.writeText "rofi-sudo-askpass.rasi" ''
    @import "~/.config/rofi/zen.rasi"
    ${askpassLayout}
  '';

  # Used for a user without the rofi theme from the dotfiles.
  rofiFallbackTheme = pkgs.writeText "rofi-sudo-askpass-fallback.rasi" ''
    * {
        bg:               ${palette.hex.bg}eb;
        line:             ${palette.hex.surface};
        fg:               ${palette.hex.fg};
        fg-dim:           ${palette.hex.base09};
        fg-muted:         ${palette.hex.base0D};
        accent:           ${palette.hex.accent};
        footer-bg:        ${palette.hex.bg}66;
        font:             "JetBrainsMono Nerd Font 12";
        background-color: transparent;
        text-color:       @fg;
    }

    window {
        location:         center;
        anchor:           center;
        background-color: @bg;
        border-radius:    20px;
        padding:          0px;
    }

    entry {
        placeholder-color: @fg-muted;
        cursor-color:      @accent;
        vertical-align:    0.5;
    }

    ${askpassLayout}
  '';

  # GUI password prompt for `sudo -A` when no terminal is available - e.g. in
  # agent sessions or neovim :Run. $1 is the sudo prompt. Darwin counterpart:
  # hosts/macbook/sudo-askpass.nix.
  askpass = pkgs.writeShellScript "sudo-askpass" ''
    escape_pango() {
      local s=$1
      s=''${s//&/&amp;}
      s=''${s//</&lt;}
      s=''${s//>/&gt;}
      printf '%s' "$s"
    }

    prompt=''${1:-sudo password:}
    cmd=""
    caller=""

    if [ -r "/proc/$PPID/cmdline" ]; then
      mapfile -d "" -t argv < "/proc/$PPID/cmdline" 2> /dev/null || argv=()
      if [ "''${#argv[@]}" -gt 0 ]; then
        argv[0]=$(${pkgs.coreutils}/bin/basename -- "''${argv[0]}")
        cmd="''${argv[*]}"
        cmd=''${cmd//$'\n'/ }
        cmd=''${cmd//$'\t'/ }
        if [ "''${#cmd}" -gt 160 ]; then
          cmd="''${cmd:0:157}..."
        fi
      fi
    fi

    if [ -r "/proc/$PPID/stat" ]; then
      stat=$(< "/proc/$PPID/stat")
      read -r _ gppid _ <<< "''${stat##*) }"
      if [ -n "''${gppid:-}" ] && [ "$gppid" -gt 1 ] 2> /dev/null; then
        caller=$(${pkgs.coreutils}/bin/readlink "/proc/$gppid/exe" 2> /dev/null || true)
        if [ -z "$caller" ] && [ -r "/proc/$gppid/comm" ]; then
          caller=$(< "/proc/$gppid/comm")
        fi
      fi
    fi

    mesg="<b>$(escape_pango "$prompt")</b>"
    [ -n "$cmd" ] && mesg+=$'\n'"<span size=\"small\" alpha=\"75%\">$(escape_pango "$cmd")</span>"
    [ -n "$caller" ] && mesg+=$'\n'"<span size=\"x-small\" alpha=\"45%\">via $(escape_pango "$caller")</span>"

    theme=${rofiFallbackTheme}
    if [ -r "$HOME/.config/rofi/zen.rasi" ]; then
      theme=${rofiTheme}
    fi

    exec ${pkgs.rofi}/bin/rofi -dmenu -password -theme "$theme" -mesg "$mesg" < /dev/null
  '';
in
{
  security.sudo.extraConfig = ''
    Defaults pwfeedback
    '';

  environment.etc."sudo.conf".text = "Path askpass ${askpass}\n";
}
