# nixos
My NixOS and nix-darwin (macOS) configurations.

## Usage

`./rebuild.sh` builds and activates the configuration for the current machine (NixOS, nix-darwin, or the standalone home-manager setup on devpod) through nh. Extra arguments are passed to nh, e.g. `./rebuild.sh --dry` or `./rebuild.sh -u`.

`./update.sh` updates all flake inputs and the packages pinned outside the flake.
