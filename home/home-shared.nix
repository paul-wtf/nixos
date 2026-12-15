{ ... }:
{
  imports = [
    ./home-headless.nix
    ./program-configs/shared/kitty.nix
    ./program-configs/shared/discord.nix
    ./program-configs/shared/thunderbird.nix
  ];
}
