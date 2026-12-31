{ config, lib, pkgs, ... }:
let
  # ServerAlive: a connection that dies silently would otherwise hang the run, and every later one, without a failure.
  sftpOption = "sftp.args='-i /etc/restic/id_ed25519 -o IdentitiesOnly=yes -o UserKnownHostsFile=/etc/restic/known_hosts -o StrictHostKeyChecking=yes -o ServerAliveInterval=60 -o ServerAliveCountMax=3'";
  restic = "${lib.getExe config.services.restic.backups.home.package} -o ${sftpOption}";

  # Not a timer of its own: two services on one repository collide on restic's exclusive lock.
  monthlyCheck = pkgs.writeShellScript "restic-monthly-check" ''
    set -eu
    stamp=/var/lib/restic-backups-home/last-check
    if [ -n "$(find "$stamp" -mtime -30 2>/dev/null)" ]; then
      echo "data check is less than 30 days old, skipping"
      exit 0
    fi
    ${restic} check --read-data-subset=10%
    touch "$stamp"
  '';
in
{
  services.restic.backups.home = {
    repositoryFile = "/etc/restic/repository";
    passwordFile = "/etc/restic/password";
    extraOptions = [ sftpOption ];
    # No `initialize`: it would replace a deleted repository with an empty one and report success.
    paths = [ "/home/paul" ];
    extraBackupArgs = [
      "--one-file-system"
      "--exclude-caches"
    ];
    exclude = [
      "/home/paul/.cache"
      "/home/paul/.local/share/Steam"
      "/home/paul/.local/share/containers"
      "/home/paul/.local/share/Trash"
      "/home/paul/.local/share/pnpm"
      "/home/paul/Videos"
      "/home/paul/Games"
      "/home/paul/Downloads"
      "/home/paul/.seadrive"
      "/home/paul/.npm"
      "/home/paul/.gradle"
      "/home/paul/.cargo"
      "/home/paul/go"
    ];
    pruneOpts = [
      "--keep-daily 7"
      "--keep-weekly 4"
      "--keep-monthly 12"
    ];
    timerConfig = {
      OnCalendar = "daily";
      Persistent = true;
      RandomizedDelaySec = "30min";
    };
  };

  systemd.services.restic-backups-home = {
    unitConfig = {
      ConditionPathExists = "/etc/restic/repository";
      OnFailure = [ "restic-backup-failed.service" ];
    };
    serviceConfig = {
      Nice = 19;
      CPUSchedulingPolicy = "idle";
      IOSchedulingClass = "idle";
      AllowedCPUs = config.systemd.services.nix-daemon.serviceConfig.AllowedCPUs;
      StateDirectory = "restic-backups-home";
      ExecStart = lib.mkMerge [
        # restic keeps refusing on a lock left by a killed run, and the module unlocks only after the backup.
        (lib.mkBefore [ "${restic} unlock" ])
        (lib.mkAfter [ "${monthlyCheck}" ])
      ];
    };
  };

  systemd.services.restic-backup-failed = {
    description = "Notify the desktop session about a failed backup";
    serviceConfig = {
      Type = "oneshot";
      User = "paul";
    };
    # The session bus is up before the notification daemon is, so sending is retried too.
    script = ''
      bus=/run/user/$(id -u)/bus
      export DBUS_SESSION_BUS_ADDRESS=unix:path=$bus
      until [ -S "$bus" ] && ${pkgs.libnotify}/bin/notify-send -u critical -a restic \
        "Backup failed" "journalctl -u restic-backups-home -e"; do
        sleep 5
      done
    '';
  };
}
