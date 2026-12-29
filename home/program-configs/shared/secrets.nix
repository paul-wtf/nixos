{ config, lib, pkgs, ... }:

# Tokens for scripts and Claude live sops-encrypted in the private claude-memory store,
# which also brings the wrappers in its bin/. This module only supplies the tools and
# this device's key; `secrets-enroll` from the store makes the key a recipient.
let
  store = "${config.home.homeDirectory}/claude-memory";
  keyFile = "${config.home.homeDirectory}/.config/sops/age/keys.txt";
in
{
  home.packages = [ pkgs.sops pkgs.age ];

  # Before ~/.local/bin, because the store wraps tools that are installed there.
  home.sessionPath = lib.mkBefore [ "${store}/bin" ];
  # sops looks elsewhere by default on macOS.
  home.sessionVariables.SOPS_AGE_KEY_FILE = keyFile;

  # Claude is not always started from a shell that has the session path, for example by
  # `claude remote-control` in a container's entrypoint.
  programs.claude-code.settings.hooks.SessionStart = [{
    hooks = [{
      type = "command";
      command = "${pkgs.writeShellScript "claude-store-path" ''
        [ -z "''${CLAUDE_ENV_FILE:-}" ] || echo 'export PATH="${store}/bin:$PATH"' >> "$CLAUDE_ENV_FILE"
      ''}";
    }];
  }];

  home.activation.sopsAgeKey = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ ! -e "${keyFile}" ]; then
      run mkdir -p -m 700 "$(dirname "${keyFile}")"
      run ${lib.getExe' pkgs.age "age-keygen"} -o "${keyFile}"
      echo "secrets: new age key, run secrets-enroll in a terminal to let this device decrypt"
    fi
  '';
}
