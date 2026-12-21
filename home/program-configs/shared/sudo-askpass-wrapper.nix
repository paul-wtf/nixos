# A command with a terminal makes sudo prompt there instead of using the
# askpass helper from /etc/sudo.conf; -A forces the helper.
{ lib, pkgs }:
pkgs.writeShellScriptBin "sudo" ''
  self=''${0%/*}
  rest=
  IFS=: read -ra dirs <<< "$PATH"
  for d in "''${dirs[@]}"; do [[ $d == "$self" ]] || rest+=''${rest:+:}$d; done
  real=$(PATH=$rest command -v sudo) || { echo "sudo: command not found" >&2; exit 127; }
  if ${lib.getExe pkgs.gnugrep} -qs '^Path askpass' /etc/sudo.conf; then
    exec "$real" -A "$@"
  fi
  exec "$real" "$@"
''
