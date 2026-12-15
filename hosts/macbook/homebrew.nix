{ ... }:
{
  homebrew = {
    enable = true;
    onActivation.upgrade = true;

    casks = [
      "brave-origin"
      "vorssaint"
      "obsidian"
      "proton-mail-bridge"
      "lunar-client"
      "raycast"
    ];
  };
}
