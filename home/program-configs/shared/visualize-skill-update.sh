#!/usr/bin/env bash
# Bumps visualize-skill/source.json to the newest commit, including the pnpm dependency hash.
set -euo pipefail

dir=$(dirname "$(readlink -f "$0")")
json="$dir/visualize-skill/source.json"
lock="$dir/../../../flake.lock"
repo="Aaryan1524/Visualize"

gh_auth=()
token=${GITHUB_TOKEN:-$(gh auth token 2>/dev/null || true)}
[[ -n $token ]] && gh_auth=(-H "Authorization: Bearer $token")

read -r rev date < <(curl -fsSL "${gh_auth[@]}" "https://api.github.com/repos/$repo/commits/HEAD" \
  | jq -r '"\(.sha) \(.commit.committer.date[:10])"')
[[ $rev =~ ^[0-9a-f]{40}$ ]] || { echo "visualize-skill: no commit found" >&2; exit 1; }

if [[ $rev == "$(jq -r .rev "$json")" ]]; then
  echo "visualize-skill: already at $rev"
  exit 0
fi

read -r hash src < <(nix --extra-experimental-features 'nix-command flakes' flake prefetch --json \
  "github:$repo/$rev" | jq -r '"\(.hash) \(.storePath)"')
version="$(jq -r .version "$src/package.json")-unstable-$date"

new=$(mktemp -d)
trap 'rm -rf "$new"' EXIT
cp "$dir/visualize-skill/default.nix" "$new/"
write() {
  jq -n --arg v "$version" --arg r "$rev" --arg h "$hash" --arg p "$1" \
    '{version: $v, rev: $r, hash: $h, pnpmHash: $p}'
}
write "" > "$new/source.json"

# The dependency hash only exists as the "got:" line of a build against an empty hash.
nixpkgs=$(jq -r '.nodes[.nodes.root.inputs.nixpkgs].locked | "github:\(.owner)/\(.repo)/\(.rev)"' "$lock")
build() {
  nix --extra-experimental-features 'nix-command flakes' build --impure --no-link --expr "
    let pkgs = (builtins.getFlake \"$nixpkgs\").legacyPackages.\${builtins.currentSystem}; in
    (pkgs.callPackage $new { })$1"
}
pnpmHash=$(build .pnpmDeps 2>&1 | sed -nE 's/^ *got: *(sha256-[^ ]+)$/\1/p' || true)
[[ -n $pnpmHash ]] || { echo "visualize-skill: could not determine pnpmHash" >&2; exit 1; }

# Keeps the old pin if the patches in default.nix no longer apply.
write "$pnpmHash" > "$new/source.json"
build ""
cp "$new/source.json" "$json"
echo "visualize-skill: now at $version"
