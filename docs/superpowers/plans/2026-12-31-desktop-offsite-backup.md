# Desktop off-site backup Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** paul-desktop backs up `/home/paul` to a Hetzner Storage Box every day with restic and notifies the desktop session when a run fails.

**Architecture:** One NixOS module, `hosts/desktop/backup.nix`, configures `services.restic.backups.home` (service, timer, pruning, `restic-home` wrapper) and adds two things the upstream module lacks: a monthly data check appended to the same service, and a failure unit that notifies the logged-in session. All secrets are files under `/etc/restic` that the flake only refers to by path.

**Tech Stack:** NixOS `services.restic` module (restic 0.20.0), systemd, libnotify, OpenSSH (SFTP on port 23).

**Spec:** `docs/superpowers/specs/2026-12-31-desktop-offsite-backup-design.md`

## Global Constraints

- The repo is public: no box name, user name, key or password in any committed file. Examples use `uXXXXXX`.
- Secrets are four root-owned 0600 files in `/etc/restic` (mode 0700): `repository`, `password`, `id_ed25519`, `known_hosts`.
- Service priority: `Nice=19`, `CPUSchedulingPolicy=idle`, `IOSchedulingClass=idle`, and the same `AllowedCPUs` the nix-daemon uses.
- Retention: `--keep-daily 7 --keep-weekly 4 --keep-monthly 12`.
- On paul-desktop only one build runs at a time; build commands go through `nvim-log run -n 30`.
- Everything committed is English; commits are signed, Conventional Commits, no tool attribution.
- Comments in Nix follow the repo rule: none unless the reason is invisible in the code, one line.
- The desktop is not switched and the PR is not merged without Paul's explicit yes.

## Review Focus

1. **A run fails before anyone is logged in** (the persistent timer fires shortly after boot): the notification must still reach the session once it exists. Pinned in Task 2, Step 1.
2. **The secret files are missing** (before setup, after a reinstall): the service is skipped, it does not fail every day. Pinned in Task 1, Step 3 and Task 4, Step 2.
3. **A run is interrupted by shutdown**: the next run succeeds without manual unlocking. Pinned in Task 4, Step 7.
4. **The box's host key does not match**: the run fails and notifies, it does not accept the new key. Pinned in Task 4, Step 8.
5. **A file cannot be read** (restic exit code 3): this counts as a failure and notifies; it is not downgraded to a warning. No code needed, the default behaves this way; the README says so in Task 3.

---

### Task 1: Backup service and timer

**Files:**
- Create: `hosts/desktop/backup.nix`
- Modify: `hosts/desktop/default.nix` (add `./backup.nix` to `imports`, after `./wireguard.nix`)

**Interfaces:**
- Produces: systemd unit `restic-backups-home.service` and `.timer`; the command `restic-home` (wrapper with repository, password and SSH options set); a `let` binding `sftpOption` in `backup.nix` that Task 2 reuses.

- [ ] **Step 1: Write `hosts/desktop/backup.nix`**

Module header `{ config, pkgs, ... }:`. Decisions the file must carry:

```nix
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
    extraBackupArgs = [ "--one-file-system" "--exclude-caches" ];
    exclude = [ /* see list below */ ];
    pruneOpts = [ "--keep-daily 7" "--keep-weekly 4" "--keep-monthly 12" ];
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
```

Exclude list, all under `/home/paul/`: `.cache`, `.local/share/Steam`, `.local/share/containers`, `.local/share/Trash`, `.local/share/pnpm`, `Videos`, `Games`, `Downloads`, `.seadrive`, `.npm`, `.gradle`, `.cargo`, `go`.

The port is not in the module: it is part of the URL in `/etc/restic/repository` (`sftp://uXXXXXX@uXXXXXX.your-storagebox.de:23/restic/paul-desktop`).

- [ ] **Step 2: Build the system**

Run: `nvim-log run -n 30 "build desktop" -- nix build -L --no-link --print-out-paths .#nixosConfigurations.desktop.config.system.build.toplevel`
Expected: exit 0, one store path. Call it `$SYS` below.

- [ ] **Step 3: Inspect the generated units**

Run: `cat $SYS/etc/systemd/system/restic-backups-home.service $SYS/etc/systemd/system/restic-backups-home.timer`
Expected, all present:
- `ConditionPathExists=/etc/restic/repository`
- `Nice=19`, `CPUSchedulingPolicy=idle`, `IOSchedulingClass=idle`, `AllowedCPUs=1-7,9-15,17-23,25-31`
- an `ExecStart=` with `backup --one-file-system --exclude-caches --exclude-file=`, one with `forget --prune --keep-daily 7 --keep-weekly 4 --keep-monthly 12`
- `Environment="RESTIC_REPOSITORY_FILE=/etc/restic/repository"` and `RESTIC_PASSWORD_FILE=/etc/restic/password`
- timer: `OnCalendar=daily`, `Persistent=true`, `RandomizedDelaySec=30min`

Run: `cat $(grep -o '/nix/store/[^ ]*exclude-patterns' $SYS/etc/systemd/system/restic-backups-home.service)`
Expected: the 13 exclude paths, one per line.

Run: `grep -r 'storagebox' hosts/ docs/ README.md`
Expected: only the `uXXXXXX` placeholder.

- [ ] **Step 4: Commit**

```bash
git add hosts/desktop/backup.nix hosts/desktop/default.nix
git commit -m "feat(desktop): back up /home to a storage box with restic"
```

### Task 2: Monthly data check and failure notification

**Files:**
- Modify: `hosts/desktop/backup.nix`

**Interfaces:**
- Consumes: `sftpOption` and the unit `restic-backups-home` from Task 1.
- Produces: unit `restic-backup-failed.service`; stamp file `/var/lib/restic-backups-home/last-check`.

- [ ] **Step 1: Add the failure unit**

`systemd.services.restic-backup-failed`: `Type=oneshot`, `User=paul`, `TimeoutStartSec=1h`. Its script waits until the socket `/run/user/$(id -u)/bus` exists (poll every 5 s), then runs `notify-send -u critical -a restic "Backup failed" "journalctl -u restic-backups-home -e"` with `DBUS_SESSION_BUS_ADDRESS=unix:path=<that socket>`. `notify-send` comes from `pkgs.libnotify` by store path.

Wire it: `systemd.services.restic-backups-home.unitConfig.OnFailure = [ "restic-backup-failed.service" ];`

The wait is what covers a failure before login; without it the message is lost.

- [ ] **Step 2: Append the monthly check to the backup service**

Add `StateDirectory = "restic-backups-home"` and append one more `ExecStart` entry with `lib.mkAfter` (the module's `ExecStart` is a list; the new entry must come after backup and prune). The entry is a `pkgs.writeShellScript` that:

- exits 0 if `/var/lib/restic-backups-home/last-check` is younger than 30 days,
- otherwise runs `restic -o <sftpOption> check --read-data-subset=10%` and touches the stamp only on success.

The service environment already carries the repository, password and cache variables, so only `-o` has to be repeated. A second timer was rejected: two services on one repository collide on restic's exclusive lock.

Add `lib` to the module arguments.

- [ ] **Step 3: Build and inspect**

Run the build from Task 1, Step 2.
Run: `cat $SYS/etc/systemd/system/restic-backups-home.service $SYS/etc/systemd/system/restic-backup-failed.service`
Expected: `OnFailure=restic-backup-failed.service`, `StateDirectory=restic-backups-home`, three `ExecStart=` lines in the order backup, forget, check script; the failed unit has `User=paul` and `TimeoutStartSec=1h`.

Run: `nix flake check -L` through `nvim-log run`.
Expected: `all checks passed!`

- [ ] **Step 4: Commit**

```bash
git add hosts/desktop/backup.nix
git commit -m "feat(desktop): check the backup monthly and notify on failure"
```

### Task 3: Setup and restore instructions

**Files:**
- Modify: `README.md` (new section `## Backup (desktop)` after `## Bootstrap notes`)
- Modify: `docs/superpowers/specs/2026-12-31-desktop-offsite-backup-design.md` (set `Status: Implemented` once Task 4 passed)

- [ ] **Step 1: Write the README section**

It must let someone with a fresh machine and no memory of this work do both jobs. Content, in this order:

1. What is backed up and what is not, in two sentences, pointing to `hosts/desktop/backup.nix` for the list.
2. Setup: the four files in `/etc/restic` with one line each on how they are created (commands from Task 4, Step 1, with `uXXXXXX`), adding the public key to the box, switching on the box's snapshot plan, comparing the scanned host key with the fingerprints Hetzner publishes.
3. Until those files exist the service is skipped, without an error.
4. Daily use: `sudo restic-home snapshots`, `sudo systemctl start restic-backups-home`, `journalctl -u restic-backups-home`.
5. Restore on this machine: `sudo restic-home restore latest --target <dir> --include <path>`.
6. Restore without this machine: what is needed (box access through the Hetzner console, the repository password from the sops store, any restic binary) and the one command.
7. A file restic cannot read fails the run on purpose.

Run the text through the humanizer before committing.

- [ ] **Step 2: Commit**

```bash
git add README.md
git commit -m "docs: backup setup and restore"
```

### Task 4: Rollout on paul-desktop

Needs from Paul: the box name, and a yes to switching the system. Nothing here is committed except the spec status.

- [ ] **Step 1: Create the secrets (values are never printed)**

```bash
sudo -A install -d -m 700 /etc/restic
sudo -A ssh-keygen -q -t ed25519 -N '' -C restic@paul-desktop -f /etc/restic/id_ed25519
sudo -A sh -c 'umask 077; head -c 32 /dev/urandom | base64 > /etc/restic/password'
sudo -A sh -c 'umask 077; echo "sftp://<user>@<host>:23/restic/paul-desktop" > /etc/restic/repository'
sudo -A sh -c 'umask 077; ssh-keyscan -p 23 -t ed25519 <host> > /etc/restic/known_hosts'
sudo -A ssh-keygen -lf /etc/restic/known_hosts
sudo -A cat /etc/restic/id_ed25519.pub
```

The fingerprint is compared with the one Hetzner documents. Paul enables SSH support, External Reachability and the snapshot plan, adds the public key to the box, and copies the password into the sops store in his own terminal. `ssh-keyscan` only works once the first two are on.

- [ ] **Step 2: Switch, with the repository file moved aside first**

Before the switch, rename `/etc/restic/repository` to `repository.off`. After `nh os switch`, run `sudo systemctl start restic-backups-home; systemctl status restic-backups-home`.
Expected: "condition unmet", unit not failed, no notification. Rename the file back.

- [ ] **Step 3: First run**

Run: `sudo restic-home init` (once; the service does not create the repository), then `sudo systemctl start --no-block restic-backups-home`, follow with `journalctl -fu restic-backups-home`.
Expected: snapshot saved, forget and check run, unit ends `inactive (dead)` with status 0. While it runs: `top` shows restic at idle priority and the desktop stays responsive (Paul's judgement).

- [ ] **Step 4: Snapshot and timer**

Run: `sudo restic-home snapshots` — one snapshot of `/home/paul`.
Run: `systemctl list-timers restic-backups-home.timer` — a next run within 24.5 h.
Run: `sudo restic-home ls latest /home/paul | grep -c -E '^/home/paul/(Videos|Games|\.cache|Downloads)/'` — 0.

- [ ] **Step 5: Restore one file and compare**

```bash
d=$(mktemp -d -p ~/.cache/scratch)
sudo restic-home restore latest --target "$d" --include /home/paul/git/nixos/flake.lock
sudo cmp "$d/home/paul/git/nixos/flake.lock" /home/paul/git/nixos/flake.lock
```
Expected: `cmp` prints nothing, exit 0. Remove `$d`.

- [ ] **Step 6: Second run is incremental**

Run the service again. Expected: finishes in minutes, the journal shows the check step skipped (stamp is fresh), `restic-home snapshots` lists two.

- [ ] **Step 7: Interrupted run**

Start the service, `sudo systemctl stop restic-backups-home` after ten seconds, start it again.
Expected: the second start succeeds without a manual `unlock`.

- [ ] **Step 8: Wrong host key**

Replace `/etc/restic/known_hosts` with a copy whose key is altered by one character, start the service.
Expected: unit fails with a host key error, a critical notification appears. Restore the file, start again, success.

- [ ] **Step 9: Set the spec to `Status: Implemented`, commit, update the PR description with these results**

```bash
git add docs/superpowers/specs/2026-12-31-desktop-offsite-backup-design.md
git commit -m "docs(desktop): mark the backup design as implemented"
```
