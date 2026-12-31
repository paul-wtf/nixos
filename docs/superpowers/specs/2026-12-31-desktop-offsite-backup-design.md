# Off-site backup of /home on paul-desktop

Date: 2026-12-31
Status: Approved, not implemented

## Goal

`/home` on paul-desktop has no second copy. A dead NVMe or a wrong `rm` loses
it. The desktop gets a daily, encrypted backup to a Hetzner Storage Box that
runs without anyone thinking about it and reports when it fails.

The system itself and `/nix` are rebuilt from this flake and stay out.

## Non-goals

- The laptop, the MacBook and devpod. Once this has run for a while, the module
  can be shared.
- System state under `/etc` and `/var`.
- Local btrfs snapshots. The daily backup already covers accidental deletion
  with one day of resolution.
- `~/Videos`. It is 282 GiB, 236 of them one recording, and the clips are on
  Fireshare.
- Detecting a backup that never starts. A failed run notifies; a machine that
  stays off for a month does not. A heartbeat monitor can come later.

## What must not happen

- The box name, the SSH key or the repository password land in this repo. It
  is public.
- The backup makes the desktop stutter. Builds already had to be limited for
  that reason.
- A run fails and nobody notices.

## Approaches

**restic over SFTP (chosen).** NixOS ships `services.restic.backups`, which
generates the service, the timer, pruning and a wrapper command. restic
encrypts on the client, deduplicates, and restores with one static binary from
any machine, the MacBook included.

**borg.** The Storage Box supports it and NixOS has `services.borgbackup`. It
is equal on the box. The restore side is the difference: the borg client has
to be compatible with the borg version the box runs, while restic only needs
SFTP.

**rclone sync or btrfs send.** `rclone sync` keeps no history, so a deleted
file is deleted on the box one day later. The Storage Box cannot receive btrfs
streams.

## Design

One new module, `hosts/desktop/backup.nix`, imported from
`hosts/desktop/default.nix`.

### What is backed up

`/home/paul`, with `--one-file-system` and `--exclude-caches`. Excluded,
because it can be downloaded or rebuilt:

| Path | Size (GiB) |
|---|---|
| `.local/share/Steam` | 640 |
| `Videos` | 282 |
| `Games` | 209 |
| `.cache` | 182 |
| `.local/share/containers` | 80 |
| `.local/share/Trash` | 79 |
| `Downloads` | 50 |
| `.seadrive` | 17 |
| `.npm`, `.gradle`, `.cargo`, `go`, `.local/share/pnpm` | 14 |

Sizes were measured on 2026-12-31. About 150 GiB remain, so the smallest box
(1 TB) has room for the history.

### Schedule and load

A system service running as root, started by a daily timer with
`Persistent=true`, so a run missed while the machine was off happens after the
next boot, with a randomized delay so it does not compete with login.

The service runs with `Nice=19`, CPU scheduling policy `idle` and IO scheduling
class `idle`. No upload limit is set. The first run uploads everything and is
started by hand at a time that suits; the daily runs upload little.

### Retention and integrity

After each backup: `forget --prune` with 7 daily, 4 weekly and 12 monthly
snapshots. Once a month, the same service also runs `restic check` on 10 % of
the data, so bit rot on the box is found before a restore needs it. A second
timer would collide with the backup on restic's exclusive lock.

### Secrets

Four files under `/etc/restic`, owned by root, mode 0600, created by hand once
and never part of the store or the repo. This is the pattern
`/etc/wireguard/mgmt.key` already uses.

| File | Content |
|---|---|
| `repository` | the SFTP URL of the repository, which contains the box name |
| `password` | the repository password |
| `id_ed25519` | the SSH key that is allowed on the box |
| `known_hosts` | the box's host key |

The module refers to them with `repositoryFile`, `passwordFile` and an SSH
option. The Storage Box listens for SFTP on port 23. The connection fails if
the host key differs from the pinned one.

Until the files exist, the service is skipped and does not fail.

The repository password also goes into the sops store, so it survives the
desktop. Without it the backup is unreadable.

### Protection against deletion

The SSH key on the desktop can delete the repository. The Storage Box's own
snapshot plan is switched on in the Hetzner console; SFTP access cannot remove
those snapshots, so a compromised or confused desktop cannot destroy the
history.

### Failure

`OnFailure=` starts a small unit that sends a critical desktop notification to
the logged-in session, the same way `clips-upload` reports problems. If nobody
is logged in yet, it waits for the session.

The service gets the lowest CPU and IO priority and the CPU set the nix-daemon
is already limited to.

## Manual steps

These are not expressible in the flake and belong in the PR description:

1. Order the Storage Box, enable SSH support, External Reachability and the
   snapshot plan.
2. Create the four files under `/etc/restic` and add the public key to the
   box.
3. Store the repository password in the sops store.
4. Create the repository with `restic-home init`; the service never does, so a
   repository that disappears fails the run.
5. Start the first run by hand.

## Acceptance

- `systemctl list-timers` shows the backup timer with a next run.
- The first run finishes and `restic snapshots` lists it.
- One file restored into a scratch directory is byte-identical to the
  original.
- `restic check` passes.
- A run forced to fail (altered host key) produces the notification.
- A run interrupted halfway is followed by a normal one.
- During a run, the desktop stays responsive.

## Plan

`docs/superpowers/plans/2026-12-31-desktop-offsite-backup.md`
