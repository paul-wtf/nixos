{ catppuccin, ... }:
{
  imports = [ catppuccin.homeModules.catppuccin ];

  # Platform-independent Catppuccin base: themes the enabled CLI/TUI programs
  # via autoEnable, except those switched off below, which use palette.nix.
  # GTK/Qt/Kvantum/cursor are Linux concepts and live in linux/theming.nix.
  catppuccin = {
    enable = true;
    autoEnable = true;
    flavor = "mocha";
    accent = "teal";

    kitty.enable = false;
    fish.enable = false;
    fzf.enable = false;
    bat.enable = false;
    delta.enable = false;
    eza.enable = false;
    starship.enable = false;
    thunderbird.enable = false;
    brave.enable = false;
    tmux.enable = false;
    nvim.enable = false;
  };
}
