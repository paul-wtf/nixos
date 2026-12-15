{ config, lib, pkgs, ... }:
{
  services.gpg-agent.pinentry.package = pkgs.pinentry_mac;

  # home-manager's launchd job starts the agent with --supervised, which only
  # understands systemd's socket activation (LISTEN_FDS, else fd 3); launchd
  # passes its sockets through launch_activate_socket instead, so the agent
  # dies with "file descriptor 3 must be valid" on every start.
  launchd.agents.gpg-agent.config = {
    ProgramArguments = lib.mkForce [
      "${config.programs.gpg.package}/bin/gpgconf"
      "--launch"
      "gpg-agent"
    ];
    Sockets = lib.mkForce null;
    KeepAlive = lib.mkForce null;
    RunAtLoad = lib.mkForce true;
  };

  # The paulwtf hosts accept only this key (fluxcd bootstrap/access-keys).
  programs.ssh.settings = lib.genAttrs
    [ "github.com" "server01" "server02" "server03" "host01" "dev" ]
    (_: { IdentityAgent = "${config.programs.gpg.homedir}/S.gpg-agent.ssh"; });
}
