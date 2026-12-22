{ lib, pkgs, ... }:
{
  imports = [
    ./home-shared.nix
    ./program-configs/linux/hyprland.nix
    ./program-configs/linux/quickshell.nix
    ./program-configs/linux/hyprlock.nix
    ./program-configs/linux/brave.nix
    ./program-configs/linux/theming.nix
    ./program-configs/linux/rofi.nix
    ./program-configs/linux/xdg-mime.nix
    ./program-configs/linux/gpg-agent.nix
    ./program-configs/linux/protonmail-bridge.nix
  ];

  home.username = "paul";
  home.homeDirectory = "/home/paul";

  # The design skills check their pages in a headless Chromium and only look in FHS paths.
  programs.claude-code.settings.env.CHROME_PATH = lib.getExe pkgs.chromium;
}
