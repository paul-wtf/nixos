{ nixcord, ... }:
{
  imports = [ nixcord.homeModules.nixcord ];
  programs.nixcord = {
    enable = true;
    # Electron Discord stays the manually installed /Applications/Discord.app.
    discord.enable = false;
    discord.phoenix.enable = true;
    discord.phoenix.sunbird.enable = true;
  };
}
