# nixos
NixOS, nix-darwin, and standalone Home Manager configurations.

## Targets

| Target | Hostname | Output |
| --- | --- | --- |
| Desktop (NixOS) | `paul-desktop` | `nixosConfigurations.desktop` |
| Laptop (NixOS) | `paul-laptop` | `nixosConfigurations.laptop` |
| MacBook (nix-darwin) | `paul-macbook` | `darwinConfigurations.macbook` |
| Devpod (Home Manager) | `devpod` | `homeConfigurations."paul@devpod"` |

## Usage

`./rebuild.sh` builds and activates the configuration for the current machine through `nh`. Extra arguments are passed to `nh`, e.g. `./rebuild.sh --dry` or `./rebuild.sh -u`.

`./update.sh` updates all flake inputs and the packages pinned outside the flake (`hosts/*/*-update.sh`, `home/program-configs/*/*-update.sh`).

## Bootstrap notes

- Import the OpenPGP signing and authentication subkeys (`A86663FE8C6B0713`) into the local keyring on a new machine (`gpg --import`).
- The first activation creates an age key in `~/.config/sops/age/keys.txt`. Run `secrets-enroll` in a terminal afterwards so the device can decrypt the tokens in the private `claude-memory` store.
- On macOS (Determinate Nix, `nix.enable = false`), add the numtide binary cache to `/etc/nix/nix.custom.conf` so `llm-agents` packages download prebuilt binaries:
  ```
  extra-substituters = https://cache.numtide.com
  extra-trusted-public-keys = niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g=
  ```
