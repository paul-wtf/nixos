{ nixcord, ... }:
{
  imports = [ nixcord.homeModules.nixcord ];

  programs.nixcord = {
    enable = true;
    discord.enable = false;
    discord.phoenix.enable = true;
    discord.phoenix.sunbird.enable = true;
  };
}
