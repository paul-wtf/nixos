{ nixcord, ... }:
{
  imports = [ nixcord.homeModules.nixcord ];
  programs.nixcord = {
    enable = true;
    # Electron Discord stays the manually installed /Applications/Discord.app.
    discord.enable = false;
    discord.phoenix.enable = true;
    discord.phoenix.sunbird.enable = true;
    # The Sunbird catalog's other plugins are WASM, which nixcord can't install.
    discord.phoenix.sunbird.plugins.show-me-your-name = ../shared/sunbird/show-me-your-name.js;
  };
}
