{ lib, nixcord, palette, pkgs, ... }:
{
  imports = [ nixcord.homeModules.nixcord ];

  programs.nixcord = {
    enable = true;
    discord.enable = false;
    discord.phoenix.enable = true;
    discord.phoenix.clientMod = "sunbird";
    # Selected in Sunbird's Themes tab: its option would make nix own every plugin setting.
    discord.phoenix.sunbird.themes.black-metal =
      pkgs.writeText "black-metal.theme.css" (import ./sunbird-theme.nix { inherit lib palette; });
  };
}
