#!/usr/bin/env bash
# Builds and activates this machine's configuration (NixOS, nix-darwin or standalone home-manager) via nh.
# Extra arguments go to nh, e.g. `./rebuild.sh --dry` or `./rebuild.sh -u`.
set -euo pipefail

flake=$(dirname "$(readlink -f "$0")")
host=$(hostname -s)

case "$(uname -s)-$host" in
  Darwin-paul-macbook) cmd=(darwin switch "$flake" -H macbook) ;;
  Linux-paul-desktop)  cmd=(os switch "$flake" -H desktop) ;;
  Linux-paul-laptop)   cmd=(os switch "$flake" -H laptop) ;;
  Linux-devpod)        cmd=(home switch "$flake" -c "paul@devpod") ;;
  *)
    echo "rebuild.sh: no configuration known for host '$host' ($(uname -s))" >&2
    exit 1
    ;;
esac

echo "rebuild.sh: $host -> nh ${cmd[*]} $*"
if command -v nh >/dev/null 2>&1; then
  exec nh "${cmd[@]}" "$@"
fi
exec nix --extra-experimental-features 'nix-command flakes' run "$flake#nh" -- "${cmd[@]}" "$@"
