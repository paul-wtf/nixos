# nixos
NixOS, nix-darwin, and standalone Home Manager configurations.

## Targets

| Target | Hostname | Output |
| --- | --- | --- |
| Desktop (NixOS) | `paul-desktop` | `nixosConfigurations.desktop` |
| Laptop (NixOS) | `paul-laptop` | `nixosConfigurations.laptop` |
| MacBook (nix-darwin) | `paul-macbook` | `darwinConfigurations.macbook` |
| Devpod (Home Manager) | `devpod` | `homeConfigurations."paul@devpod"` |

## Usage

`./rebuild.sh` builds and activates the configuration for the current machine through `nh`. Extra arguments are passed to `nh`, e.g. `./rebuild.sh --dry` or `./rebuild.sh -u`.

`./update.sh` updates all flake inputs and the packages pinned outside the flake (`hosts/*/*-update.sh`, `home/program-configs/*/*-update.sh`).

## Bootstrap notes

- Import the OpenPGP signing and authentication subkeys (`A86663FE8C6B0713`) into the local keyring on a new machine (`gpg --import`).
- The first activation creates an age key in `~/.config/sops/age/keys.txt`. Run `secrets-enroll` in a terminal afterwards so the device can decrypt the tokens in the private `claude-memory` store.
- On macOS (Determinate Nix, `nix.enable = false`), add the numtide binary cache to `/etc/nix/nix.custom.conf` so `llm-agents` packages download prebuilt binaries:
  ```
  extra-substituters = https://cache.numtide.com
  extra-trusted-public-keys = niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g=
  ```

## Backup (desktop)

`paul-desktop` backs up `/home/paul` to a Hetzner Storage Box with restic every day, and a failed run sends a desktop notification. `~/Videos` is not backed up, and neither are games, downloads or caches; [`hosts/desktop/backup.nix`](hosts/desktop/backup.nix) has the full list of exclusions, the schedule and the retention.

### Setup

In the box's settings in the Hetzner console, enable SSH support and External Reachability, which may take a few minutes to apply. Under Snapshots, enable automatic snapshots: the desktop's key can delete the repository, but not those snapshots.

Create the files in `/etc/restic`, with the box's user name in place of `uXXXXXX`:

```bash
# directory only root can enter
sudo install -d -m 700 /etc/restic
# SSH key for the box
sudo ssh-keygen -q -t ed25519 -N '' -C restic@paul-desktop -f /etc/restic/id_ed25519
# repository password; if a repository already exists, write its stored password here instead
sudo sh -c 'umask 077; head -c 32 /dev/urandom | base64 > /etc/restic/password'
# the box's host key
sudo sh -c 'umask 077; ssh-keyscan -p 23 -t ed25519 uXXXXXX.your-storagebox.de > /etc/restic/known_hosts'
sudo ssh-keygen -lf /etc/restic/known_hosts
```

Compare the printed fingerprint with the [ones Hetzner publishes](https://docs.hetzner.com/storage/storage-box/general/#ssh-host-keys). Then add the public key to the box (this asks for the box's password):

```bash
sudo cat /etc/restic/id_ed25519.pub | ssh -p 23 uXXXXXX@uXXXXXX.your-storagebox.de install-ssh-key
```

Copy `/etc/restic/password` into the sops store in the private `claude-memory` repo. Without it the backup cannot be read.

Write the repository URL last. As long as `/etc/restic/repository` is missing, the service is skipped without an error.

```bash
sudo sh -c 'umask 077; echo "sftp://uXXXXXX@uXXXXXX.your-storagebox.de:23/restic/paul-desktop" > /etc/restic/repository'
```

For a new repository, create it once. The service never does this itself, so a repository that disappears fails the run instead of being replaced by an empty one.

```bash
sudo restic-home init
```

Then start the first run by hand at a time that suits, because it uploads everything:

```bash
sudo systemctl start --no-block restic-backups-home
journalctl -fu restic-backups-home
```

After a reinstall there is nothing to create, and you should [restore](#restore) before the first run. Stop the timer until then with `sudo systemctl stop restic-backups-home.timer`, and start it again afterwards.

### Daily use

```bash
sudo restic-home snapshots                 # list the snapshots
sudo systemctl start restic-backups-home   # back up now
journalctl -u restic-backups-home          # what the last runs did
```

A file restic cannot read fails the run on purpose. The snapshot is still saved, but pruning and the data check are skipped until the file is readable or excluded.

### Restore

`latest` is the newest snapshot. After a loss or a reinstall, list the snapshots first and give the ID of one made before it, because a later run may have saved an empty or damaged home.

On this machine, files land below `<dir>` with their full path (`<dir>/home/paul/...`):

```bash
sudo restic-home snapshots
sudo restic-home restore latest --target <dir> --include <path>
```

Without this machine you need access to the box (add a key or set its password in the Hetzner console, with External Reachability on), the repository password from the sops store, and any restic binary with an SSH client. Opening the sops store takes another enrolled device or the gpg key.

```bash
repo=sftp://uXXXXXX@uXXXXXX.your-storagebox.de:23/restic/paul-desktop
restic -r "$repo" snapshots
restic -r "$repo" restore latest --target <dir>
```
