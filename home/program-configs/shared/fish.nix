{ ... }:
{
  programs.fish = {
    enable = true;
    # Carapace handles completions; manpage scraping slows down every switch.
    generateCompletions = false;
    # Startup overview: hyfetch (teal-sky modules from fastfetch.nix) only in the
    # first interactive fish per terminal window — nested shells, nvim terminals
    # and tmux splits stay quiet.
    interactiveShellInit = ''
      set -g fish_greeting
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
  # bat/eza also get catppuccin-themed via autoEnable this way.
  programs.ripgrep.enable = true;
  programs.eza.enable = true;
  programs.bat.enable = true;

  programs.carapace = {
    enable = true;
    enableFishIntegration = true;
  };

  programs.fzf = {
    enable = true;
    enableFishIntegration = true;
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
