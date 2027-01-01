{ dotfiles, ... }:
{
  xdg.configFile."rofi".source = "${dotfiles}/.config/rofi";
}
