{ lib, pkgs, ... }:
{
  # Pin IdentityAgent per host so SSH sessions with agent forwarding still reach
  # the local gpg-agent authentication subkey for GitHub and paulwtf hosts.
  programs.ssh.settings = lib.genAttrs
    [ "github.com" "server01" "server02" "server03" "host01" "dev" ]
    (_: { IdentityAgent = "\${XDG_RUNTIME_DIR}/gnupg/S.gpg-agent.ssh"; });

  # Qt pinentry: Hyprland has no gcr-prompter for pinentry-gnome3, and curses
  # has no terminal when git runs from a GUI or headless tool.
  services.gpg-agent.pinentry.package = pkgs.pinentry-qt;
}
