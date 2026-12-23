{ pkgs, tidaluna, oxytide, ... }:
{
  imports = [ ./yabai.nix ./codesign.nix ./homebrew.nix ./sudo-askpass.nix ];

  fonts.packages = [ pkgs.nerd-fonts.jetbrains-mono ];

  nixpkgs.hostPlatform = "aarch64-darwin";
  nixpkgs.config.allowUnfree = true;

  networking.hostName = "paul-macbook";

  # nix-darwin requires a primary user for user-scoped options (homebrew, defaults).
  system.primaryUser = "paulweber";
  users.users.paulweber.home = "/Users/paulweber";

  # Nix is managed by Determinate Nix (its own daemon) — nix-darwin must NOT
  # manage the Nix installation as well, otherwise activation breaks.
  nix.enable = false;

  programs.fish.enable = true;

  # Official TIDAL.app (aarch64-darwin, unfree) with injected TidaLuna directly
  # from the flake's own nixpkgs pin.
  environment.systemPackages = [
    tidaluna.packages.${pkgs.stdenv.hostPlatform.system}.default
    oxytide.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];

  # Touch ID for sudo, including inside tmux/screen via pam_reattach.
  security.pam.services.sudo_local = {
    touchIdAuth = true;
    reattach = true;
  };

  system.defaults = {
    NSGlobalDomain = {
      AppleInterfaceStyle = "Dark";
      NSAutomaticWindowAnimationsEnabled = false;
      # Roughly matches Hyprland's repeat_delay=300 / repeat_rate=35.
      InitialKeyRepeat = 20;
      KeyRepeat = 2;
    };
    dock = {
      mru-spaces = false;
      autohide = true;
      autohide-delay = 0.0;
      expose-animation-duration = 0.1;
    };
    finder = {
      AppleShowAllExtensions = true;
      ShowPathbar = true;
    };
    CustomUserPreferences."com.brave.Browser.origin" = {
      BraveRewardsDisabled = true;
      BraveWalletDisabled = true;
      BraveVPNDisabled = true;
      BraveAIChatEnabled = false;
      BraveNewsDisabled = true;
      DefaultSearchProviderEnabled = true;
      DefaultSearchProviderName = "Brave";
      DefaultSearchProviderSearchURL = "https://search.brave.com/search?q={searchTerms}";
      DefaultSearchProviderSuggestURL = "https://search.brave.com/complete/search?output=chrome&q={searchTerms}";
      NewTabPageLocation = "https://search.brave.com";
    };
  };

  system.stateVersion = 5;
}
