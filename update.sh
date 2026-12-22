#!/usr/bin/env bash
# Updates every flake input, then every package pinned outside the flake (hosts/*/*-update.sh, home/program-configs/*/*-update.sh).
set -euo pipefail

cd "$(dirname "$(readlink -f "$0")")"
nix --extra-experimental-features 'nix-command flakes' flake update
shopt -s nullglob
failed=()
for script in hosts/*/*-update.sh home/program-configs/*/*-update.sh; do
  [[ -x $script ]] || continue
  if ! "$script"; then
    echo "update.sh: $script failed" >&2
    failed+=("$script")
  fi
done

if (( ${#failed[@]} > 0 )); then
  printf 'update.sh: failed scripts:\n' >&2
  printf '  - %s\n' "${failed[@]}" >&2
  exit 1
fi
