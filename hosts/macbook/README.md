# macbook (nix-darwin)

## Window manager: yabai + skhd (BSP = dwindle)

The WM is **yabai** (real binary space partitioning, equivalent to Hyprland's dwindle) with
**skhd** as the hotkey daemon and **JankyBorders** for the window border.

## Initial setup (order matters!)

1. **Partially disable SIP** (needed for yabai's Scripting Addition = space control):
   - Reboot into recoveryOS: shut down the Mac, then hold the power button until
     "Loading startup options" appears → **Options** → open Terminal.
   - Run there: `csrutil enable --without fs --without debug --without nvram`
     (yabai's recommended partial disable; NOT a full `csrutil disable`).
   - Reboot.
2. `./rebuild.sh` (or, the very first time,
   `sudo nix run nix-darwin/master#darwin-rebuild -- switch --flake .#macbook`).
3. **Reboot.** The first switch sets the boot-arg `-arm64e_preview_abi`, which yabai
   needs to load its Scripting Addition on Apple Silicon. It only takes effect after a reboot.
4. Grant the **Accessibility permission** for **yabai** AND **skhd**
   (System Settings → Privacy & Security → Accessibility). The entries are
   `/usr/local/libexec/nix-codesign/yabai` and `.../skhd`, not store paths;
   see "Stable Accessibility grant" below.
5. Restart yabai/skhd (`launchctl kickstart -k gui/$(id -u)/org.nixos.yabai`
   and `... org.nixos.skhd` — NOT `yabai --restart-service`, which manages yabai's
   own launchd plists and starts a second instance next to the org.nixos.* services)
   or log out and back in. The 10 spaces are created automatically when yabai starts.

## Stable Accessibility grant

TCC ties the Accessibility grant of a bare binary to its path and its code
signature requirement. Nix store paths change with every flake update that
touches the build inputs, and yabai's ad-hoc cdhash often changes too, so a
grant on the store binary is lost after almost every update.

`codesign.nix` therefore copies yabai and skhd to `/usr/local/libexec/nix-codesign/`
during activation and signs them with a local self-signed certificate; the
launchd agents run those copies (`Program`). The grant then matches
`identifier yabai and certificate leaf = H"…"` and survives rebuilds.

- The certificate and its keychain are created on the first activation in
  `/var/db/nix-codesign/` (root only). If that directory is deleted, the next
  switch creates a new certificate and the grant has to be given once more.
- `sudo yabai --load-sa` keeps using the store binary, because nix-darwin's
  sudoers rule pins that binary's sha256.
- `ps` still shows the store path. That is only argv[0]; the executable is the
  signed copy (`launchctl print gui/$(id -u)/org.nixos.yabai | grep program`).

## After macOS updates

If `lalt-1..0` stops switching spaces, run `sudo yabai --load-sa` (passwordless
thanks to nix-darwin) and check its output and exit code:

- Exit 0: the Scripting Addition had been unloaded and is back.
- Exit 1 without output: the Scripting Addition did not start in the Dock, or yabai does
  not know this macOS version yet. A notification says which. For the second case, look
  for new patterns in [asmvik/yabai#2802](https://github.com/asmvik/yabai/issues/2802) and
  [#2832](https://github.com/asmvik/yabai/issues/2832), then update `yabai-macos27.patch`.
- `missing required nvram boot-arg '-arm64e_preview_abi'`: run `./rebuild.sh`, which
  sets it again, then reboot. If `nvram boot-args` already shows it, just reboot.
- An error about System Integrity Protection: the update reverted the partial SIP
  disable, repeat step 1.

`yabai -m space --focus N` won't tell you: it exits 0 even when the Scripting
Addition is not loaded.

## Manual / non-declarative items
- SIP partial disable (recoveryOS, security boundary — not automatable).
- Accessibility permission for yabai + skhd (one-time).
- Launcher: **Raycast** (hotkey `alt+shift-return` via skhd → `open raycast://`).
  Not declarable (Raycast config is GUI/cloud). Sol/Ueli were considered:
  Ueli is deprecated (Gatekeeper), Sol would be the alternative — staying with Raycast for now.

## Keybinds (modifier = left Option `lalt`; right Option stays free for German layout)
- `lalt-return` kitty · `lalt+shift-q` close · `lalt-f` fullscreen · `lalt-v` float
- `lalt-j` toggle split direction (dwindle) · `lalt-e` Finder · `lalt+shift-return` Raycast
- `lalt-←/→/↑/↓` focus · `lalt+shift-←/→/↑/↓` warp · `lalt+ctrl-←/→/↑/↓` resize
- `lalt+cmd-←/→` move window to prev/next display
- `lalt-1..0` space 1..10 · `lalt+shift-1..0` window → space
- Mouse: `alt`+left-drag = move, `alt`+right-drag = resize

## Troubleshooting

**Border flickers / disappears periodically (~100ms every few seconds):**
A second borders instance is running (typically: a Homebrew leftover from an earlier
manual yabai attempt) that collides with the nix `org.nixos.jankyborders` service —
the nix service then flaps (`launchctl print gui/$(id -u)/org.nixos.jankyborders`
shows `state = spawn scheduled`, `runs` keeps increasing). Check:
```
launchctl list | grep -iE 'yabai|skhd|border'   # only org.nixos.* may be running
brew list | grep -iE 'yabai|skhd|borders'        # no Homebrew WM tools
```
Remove the Homebrew leftover: `brew uninstall borders` and
`rm ~/Library/LaunchAgents/homebrew.mxcl.borders.plist`, then
`launchctl kickstart -k gui/$(id -u)/org.nixos.jankyborders`.
As a general rule: the WM stack (yabai/skhd/borders) goes through nix ONLY, never additionally via Homebrew.

## Determinate Nix binary cache

Because `nix.enable = false`, `common/nix.nix` does not manage `/etc/nix/nix.custom.conf` on macOS. Add the numtide substituter there once so `llm-agents` packages download prebuilt binaries:

```
extra-substituters = https://cache.numtide.com
extra-trusted-public-keys = niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g=
```
