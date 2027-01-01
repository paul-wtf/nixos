{ palette, ... }:
{
  programs.fish = {
    enable = true;
    # Carapace handles completions; manpage scraping slows down every switch.
    generateCompletions = false;
    # Startup overview: hyfetch (modules from fastfetch.nix) only in the first
    # interactive fish per terminal window — nested shells, nvim terminals and
    # tmux splits stay quiet.
    interactiveShellInit = with palette; ''
      set -g fish_greeting
      set -g fish_color_normal ${fg}
      set -g fish_color_command ${fg}
      set -g fish_color_keyword ${base0E}
      set -g fish_color_quote ${base0B}
      set -g fish_color_redirection ${base0C}
      set -g fish_color_end ${base0E}
      set -g fish_color_error ${base08}
      set -g fish_color_param ${dim}
      set -g fish_color_option ${dim}
      set -g fish_color_comment ${muted}
      set -g fish_color_autosuggestion ${muted}
      set -g fish_color_operator ${base0C}
      set -g fish_color_escape ${base0C}
      set -g fish_color_gray ${muted}
      set -g fish_color_cancel ${base08}
      set -g fish_color_status ${base08}
      set -g fish_color_cwd ${base0A}
      set -g fish_color_user ${base08}
      set -g fish_color_host ${fg}
      set -g fish_color_host_remote ${base0B}
      set -g fish_pager_color_prefix ${base0C}
      set -g fish_pager_color_completion ${fg}
      set -g fish_color_selection --background=${surface}
      set -g fish_color_search_match --background=${surface}
      set -g fish_pager_color_description ${dim}
      set -g fish_pager_color_progress ${dim}
      set -g fish_pager_color_selected_background --background=${surface}
      if not set -q __greeting_shown; and not set -q NVIM
          set -gx __greeting_shown 1
          command -q hyfetch; and hyfetch
      end
    '';
    shellAliases = {
      ls = "eza -la --group-directories-first --icons auto";
      cat = "bat";
      devpod = "kubectl exec -n devpod pods/devpod-7db4654bc5-xr6q8 -it -- tmux attach";
    };
    functions.claude = ''
      if set -q TMUX
        command claude $argv
      else
        tmux new claude $argv
      end
    '';
  };

  # Install the alias targets right next to the aliases so they exist on
  # every platform (on the Mac they used to come from Homebrew only).
  programs.ripgrep.enable = true;
  programs.eza.enable = true;
  programs.bat = {
    enable = true;
    # Follows the terminal's ANSI colors, which kitty.nix sets from the palette.
    config.theme = "base16";
  };

  programs.carapace = {
    enable = true;
    enableFishIntegration = true;
  };

  programs.fzf = {
    enable = true;
    enableFishIntegration = true;
    colors = with palette.hex; {
      inherit bg fg;
      "bg+" = surface;
      "fg+" = fg;
      hl = warn;
      "hl+" = warn;
      info = dim;
      prompt = fg;
      pointer = fg;
      marker = warn;
      spinner = dim;
      header = base08;
      border = line;
      label = fg;
      "selected-bg" = line;
    };
  };

  programs.zoxide = {
    enable = true;
    enableFishIntegration = true;
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  home.sessionPath = [ "$HOME/.local/bin" ];
}
