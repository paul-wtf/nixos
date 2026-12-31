{ config, ... }:
let
  sftpOption = "sftp.args='-i /etc/restic/id_ed25519 -o IdentitiesOnly=yes -o UserKnownHostsFile=/etc/restic/known_hosts -o StrictHostKeyChecking=yes'";
in
{
  services.restic.backups.home = {
    repositoryFile = "/etc/restic/repository";
    passwordFile = "/etc/restic/password";
    extraOptions = [ sftpOption ];
    initialize = true;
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
    unitConfig.ConditionPathExists = "/etc/restic/repository";
    serviceConfig = {
      Nice = 19;
      CPUSchedulingPolicy = "idle";
      IOSchedulingClass = "idle";
      AllowedCPUs = config.systemd.services.nix-daemon.serviceConfig.AllowedCPUs;
    };
  };
}
