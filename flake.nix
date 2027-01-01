{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # ALSA and GL load the system's plugins into the process, so its glibc must
    # not be older than the system's.
    oxytide = {
      url = "github:wildesPepega/oxytide";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixcord = {
      url = "github:FlameFlag/nixcord";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.nixpkgs-packages.follows = "nixpkgs";
      inputs.nixpkgs-ci.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
      inputs.nix-darwin.follows = "nix-darwin";
    };
    catppuccin = {
      url = "github:catppuccin/nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    catppuccin-tmux = {
      url = "github:catppuccin/tmux";
      flake = false;
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    dotfiles = {
      url = "github:paul-wtf/dotfiles";
      flake = false;
    };
    rodecaster-volume-bridge = {
      url = "github:paul-wtf/rodecaster-volume-bridge";
      flake = false;
    };
    streamcontroller-tidal = {
      url = "github:paul-wtf/streamcontroller-tidal";
      flake = false;
    };
    humanizer = {
      url = "github:blader/humanizer";
      flake = false;
    };
    antialgorithm = {
      url = "github:mankidev/antialgorithm";
      flake = false;
    };
    ai-studio-skill = {
      url = "github:scrolltide/ai-studio-skill";
      flake = false;
    };
    taste-skill = {
      url = "github:Leonxlnx/taste-skill";
      flake = false;
    };
    # No nixpkgs follows: the binary cache only serves builds against the
    # flake's own pinned nixpkgs.
    llm-agents.url = "github:numtide/llm-agents.nix";
  };

  outputs = { self, nixpkgs, home-manager, nix-darwin, disko, dotfiles, rodecaster-volume-bridge, streamcontroller-tidal, oxytide, nixcord, catppuccin, catppuccin-tmux, humanizer, antialgorithm, ai-studio-skill, taste-skill, llm-agents, ... }:
  let
    claudeSkills = { inherit antialgorithm ai-studio-skill taste-skill; };
    palette = import ./palette.nix { inherit (nixpkgs) lib; };
    hmDefaults = {
      home-manager.useGlobalPkgs = true;
      home-manager.useUserPackages = true;
      # Back up imperatively created files as *.hm-bak instead of failing activation.
      home-manager.backupFileExtension = "hm-bak";
    };
    mkHost = host: nixpkgs.lib.nixosSystem {
      specialArgs = { inherit nixpkgs oxytide catppuccin palette streamcontroller-tidal llm-agents; };
      modules = [
        { nixpkgs.hostPlatform = "x86_64-linux"; }
        ./hosts/${host}
        disko.nixosModules.disko
        home-manager.nixosModules.home-manager
        hmDefaults
        {
          home-manager.extraSpecialArgs = { inherit dotfiles rodecaster-volume-bridge nixcord catppuccin catppuccin-tmux palette humanizer claudeSkills llm-agents; };
          home-manager.users.paul = import ./home/home-linux.nix;
        }
      ];
    };
    mkDarwin = host: nix-darwin.lib.darwinSystem {
      specialArgs = { inherit oxytide palette; };
      modules = [
        ./hosts/${host}
        home-manager.darwinModules.home-manager
        hmDefaults
        {
          home-manager.extraSpecialArgs = { inherit catppuccin catppuccin-tmux palette humanizer claudeSkills nixcord llm-agents; };
          home-manager.users.paulweber = import ./home/home-darwin.nix;
        }
      ];
    };
  in {
    lib.palette = palette;

    nixosConfigurations = {
      desktop = mkHost "desktop";
      laptop  = mkHost "laptop";
    };

    darwinConfigurations = {
      macbook = mkDarwin "macbook";
    };

    homeConfigurations."paul@devpod" = home-manager.lib.homeManagerConfiguration {
      pkgs = import nixpkgs { system = "x86_64-linux"; config.allowUnfree = true; };
      extraSpecialArgs = { inherit catppuccin catppuccin-tmux palette humanizer claudeSkills llm-agents; };
      modules = [ ./home/home-devpod.nix ];
    };

    # Evaluate every Linux host without building unfree/multi-GB packages.
    checks.x86_64-linux.eval-hosts =
      let
        pkgs = nixpkgs.legacyPackages.x86_64-linux;
        drvs = [
          self.nixosConfigurations.desktop.config.system.build.toplevel.drvPath
          self.nixosConfigurations.laptop.config.system.build.toplevel.drvPath
          self.homeConfigurations."paul@devpod".activationPackage.drvPath
        ];
      in
      pkgs.writeText "eval-hosts" (builtins.concatStringsSep "\n" (map builtins.unsafeDiscardStringContext drvs));

    packages.x86_64-linux.home-manager = home-manager.packages.x86_64-linux.home-manager;
    packages.x86_64-linux.nh = nixpkgs.legacyPackages.x86_64-linux.nh;
    packages.aarch64-darwin.nh = nixpkgs.legacyPackages.aarch64-darwin.nh;
  };
}
