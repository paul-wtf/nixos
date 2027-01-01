{ pkgs, ... }:
{
  fonts.packages = with pkgs; [
    nerd-fonts.jetbrains-mono
    inter # lyrics on the Quickshell dashboard
  ];
}
