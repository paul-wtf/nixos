# Black Metal (Bathory) palette implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Move every host from Catppuccin Mocha to Black Metal (Bathory), with all colors read from one `palette.nix`.

**Architecture:** `palette.nix` is a plain attribute set, passed to every module as the argument `palette`. Each app's Nix file maps palette roles to its own settings. Apps are moved off the Catppuccin module one at a time, each switching its own port off, and the module is removed last, so every commit evaluates. The dotfiles (Quickshell, rofi) repeat the values by hand and go first in their own pull request.

**Tech stack:** Nix flakes, home-manager, nix-darwin, QML (Quickshell), rofi `.rasi`, tmux, Lua (Neovim).

**Spec:** `docs/superpowers/specs/2027-01-01-black-metal-palette-design.md`

## Global constraints

- Two repositories, one branch name in both: `feat/black-metal-palette`. This repo already has the branch with the spec and this plan. The dotfiles live in `~/git/dotfiles`.
- No color literal in an app's Nix file. Read `palette.<role>` (bare hex), `palette.hex.<role>` (with `#`) or `palette.rgb.<role>` (`"231;138;83"`). The two exceptions are the SDDM substitution table and the cursor theme's name.
- No change to layout, fonts, spacing or behavior.
- No Stylix, no other theming framework.
- `background_opacity` in kitty stays as it is.
- Conventional Commits, signed. Never switch signing off.
- On the desktop, run one build at a time with at most 28 threads: `--max-jobs 1 --cores 28`.
- Nothing is merged, pinned or switched by this plan. It ends with two open pull requests and a green build. The rollout section at the end needs a go-ahead per step.
- Every `nix eval` below is written for the desktop host. `P` stands for `.#nixosConfigurations.desktop.config.home-manager.users.paul`.

## Review focus

1. **A syntax error in the shell's QML takes the whole shell down at the switch.** Task D1 parses every changed file with `qmlformat`; the rollout has a live check before the switch and the rollback command.
2. **A host without Quickshell's state files** (fresh install, the laptop's first boot) has no `rofi-live.rasi` and no `accent-hyprlock.conf`. rofi and hyprlock must then show the palette's accent, not teal. Task N8 tests the seed files and hyprlock's default.
3. **A user without the dotfiles' rofi theme** gets the askpass fallback theme. Task N8 tests that its colors come from the palette.
4. **The hosts nobody looks at during the work** (`laptop`, `macbook`, `paul@devpod`) must still evaluate. Task N11 evaluates all of them.
5. **A color the SDDM table does not cover** would leave a Mocha color on the login screen. Task N9 makes the build fail on it.

---

## Part 1: dotfiles

### Task D1: Quickshell colors and the fixed accent

**Files:**
- Modify: `.config/quickshell/Theme.qml`
- Modify: `.config/quickshell/CoverAccent.qml`
- Modify: `.config/quickshell/accent.js`
- Modify: `.config/quickshell/BarButton.qml:19`, `SearchItem.qml:9,19,25,40,64,76`, `SearchResults.qml:110,119,124`
- Modify: `.config/quickshell/Wallpaper.qml:10`
- Create: `tests/no-mocha.sh`

**Interfaces:**
- Produces: `Theme.clrAccent` (color), `Theme.coverAccent` (bool, `false`), `Theme.wallpaperLight` (color). `tests/no-mocha.sh <path>...` exits 1 and prints each hit if a Mocha hex value occurs under a path.

- [ ] **Step 1: Write `tests/no-mocha.sh`**

A bash script that runs `grep -RniE` over its arguments for the 26 Mocha colors, with or without `#`, skipping binary files:
`f5e0dc f2cdcd f5c2e7 cba6f7 f38ba8 eba0ac fab387 f9e2af a6e3a1 94e2d5 89dceb 74c7ec 89b4fa b4befe cdd6f4 bac2de a6adc8 9399b2 7f849c 6c7086 585b70 45475a 313244 1e1e2e 181825 11111b`.
Exit 1 with the hits printed if any are found, exit 0 with `clean` otherwise.

- [ ] **Step 2: Run it and see it fail**

Run: `tests/no-mocha.sh .config/quickshell`
Expected: exit 1, hits in `Theme.qml`, `BarButton.qml`, `SearchItem.qml`, `SearchResults.qml`.

- [ ] **Step 3: Set the palette in `Theme.qml`**

| Property | Value | Property | Value |
|---|---|---|---|
| `panelBg`, `panelBgDeep`, `barBg` | `#000000` | `clrBlue` | `#888888` |
| `vizBarTop` | `#e6e6e6` | `clrGreen` | `#5f8787` |
| `clrCrust`, `clrBase` | `#000000` | `clrYellow` | `#fbcb97` |
| `clrSurface0` | `#222222` | `clrPeach` | `#fbcb97` |
| `clrSurface1` | `#333333` | `clrRed` | `#e78a53` |
| `clrText` | `#c1c1c1` | `clrTeal` | `#5f8787` |
| `clrSubtext0` | `#999999` | `clrSky` | `#c1c1c1` |
| `clrSubtext1` | `#aaaaaa` | `clrSapphire` | `#888888` |
| `notifBg`, `searchBg` | `#121212` | `clrMauve`, `clrPink` | `#999999` |
| `sheetBg` | `#eb000000` | `clrAccent` (new) | `#c1c1c1` |
| | | `wallpaperLight` (new) | `#e78a53` |

`frameBg` becomes `panelBg` in both modes. Put one comment above the hue-named properties: the names are slots kept from the previous palette, and Black Metal (Bathory) has only teal, orange and peach.

- [ ] **Step 4: Fix the accent**

In `Theme.qml` add `readonly property bool coverAccent: false`. `accentTarget` is `CoverAccent.color` only when `coverAccent && CoverAccent.valid`, otherwise `clrAccent`; `accentHex` follows the same rule. In `CoverAccent.qml`, `request()` returns at once while `Theme.coverAccent` is false. In `accent.js`, `avoidAlert` keeps away from hue `22.3` (`#e78a53`) instead of `343.3`, and its comment names the new color.

- [ ] **Step 5: Replace the ten literals and light the wallpaper**

`#313244` → `Theme.clrSurface0`, `#cdd6f4` → `Theme.clrText`, `#89dceb` → `Theme.clrSky`. The hover white in `SearchItem.qml:64` stays. In `SearchItem.qml` the three `Qt.rgba(0.706, 0.745, 0.996, a)` become `Qt.alpha(Theme.clrAccent, a)` with their alpha kept, and `Qt.rgba(24, 24, 37, 0.5)` on line 40 becomes `Qt.alpha(Theme.panelBg, 0.5)`. That line passes 0 to 255 where QML expects 0 to 1; name the fix in the commit message.
`Wallpaper.qml`: `accent` is `Theme.wallpaperLight` instead of `Theme.accent`, and the file's header comment says so.

- [ ] **Step 6: Check**

Run: `tests/no-mocha.sh .config/quickshell` → `clean`.
Run: `for f in Theme CoverAccent BarButton SearchItem SearchResults; do nix shell nixpkgs#kdePackages.qtdeclarative -c qmlformat .config/quickshell/$f.qml > /dev/null || echo "PARSE ERROR $f"; done` → no output.
Run: `nix shell nixpkgs#nodejs -c node --check .config/quickshell/accent.js` → exit 0.
Run: `grep -c 'c8eef5' .config/quickshell/Theme.qml` → `0`.
Run: `grep -rnE 'Qt\.rgba\((0\.706|24,)' .config/quickshell` → no output.

- [ ] **Step 7: Commit**

`feat(quickshell): switch to Black Metal (Bathory) with a fixed accent`

### Task D2: rofi

**Files:**
- Rename: `.config/rofi/catppuccin-zen.rasi` → `.config/rofi/zen.rasi`
- Modify: `.config/rofi/config.rasi:23`, `.config/rofi/launcher.rasi:1`, `.config/quickshell/scripts/powermenu.sh:13`

**Interfaces:**
- Produces: `~/.config/rofi/zen.rasi`, the name Task N8 refers to.

- [ ] **Step 1: See the check fail**

Run: `tests/no-mocha.sh .config/rofi` → exit 1.

- [ ] **Step 2: Rename and recolor**

`git mv` the file and update the three references. Values in `zen.rasi`:

| Variable | Value | Variable | Value |
|---|---|---|---|
| `bg` | `#000000eb` | `accent-fg` | `#000000` |
| `line` | `#222222` | `urgent` | `#e78a53` |
| `fg` | `#c1c1c1` | `selected-bg` | `#c1c1c124` |
| `fg-dim` | `#aaaaaa` | `selected-fg` | `#c1c1c1` |
| `fg-muted` | `#888888` | `footer-bg` | `#00000066` |
| `accent` | `#c1c1c1` | `highlight` | `bold #c1c1c1` |

- [ ] **Step 3: Check**

Run: `tests/no-mocha.sh .config/rofi` → `clean`.
Run: `grep -rn 'catppuccin-zen' .config` → no output.
Run: `rofi -theme "$PWD/.config/rofi/launcher.rasi" -dump-theme > /dev/null` → exit 0, no parse error on stderr.

- [ ] **Step 4: Commit**

`feat(rofi): switch to Black Metal (Bathory)`

### Task D3: MangoHud

**Files:**
- Modify: `.config/MangoHud/MangoHud.conf:27-48`, `.config/MangoHud/presets.conf:31,63`

- [ ] **Step 1: See the check fail**

Run: `tests/no-mocha.sh .config/MangoHud` → exit 1.

- [ ] **Step 2: Recolor**

`text_color` `c1c1c1`; the ten label colors that are `7f849c` today `888888`; `frametime_color` `c1c1c1`; `horizontal_separator_color` `333333`; `fps_color` `e78a53,fbcb97,c1c1c1`; `cpu_load_color` `c1c1c1,c1c1c1,e78a53`; both `background_color=181825` `000000`. Alpha values stay.

- [ ] **Step 3: Check, commit, open the pull request**

Run: `tests/no-mocha.sh .config/MangoHud .config/quickshell .config/rofi` → `clean`.
Commit `feat(mangohud): switch to Black Metal (Bathory)`, push, and open a pull request against `master`. Do not merge it.

---

## Part 2: this repo

### Task N1: The palette

**Files:**
- Create: `palette.nix`
- Create: `palette-check.sh` (a copy of the dotfiles' `tests/no-mocha.sh`)
- Modify: `flake.nix`

**Interfaces:**
- Produces: the module argument `palette` on every configuration, and the flake output `lib.palette`. Attributes: `base00`…`base0F` and the roles `bg panel surface line muted dim fg accent onAccent alert warn ok`, all bare lowercase hex; `palette.hex.<name>` with a leading `#`; `palette.rgb.<name>` as `"R;G;B"` in decimal; `palette.name`.

- [ ] **Step 1: See the test fail**

Run: `nix eval --raw .#lib.palette.hex.alert`
Expected: error, the flake has no output `lib`.

- [ ] **Step 2: Write `palette.nix`**

A function `{ lib }:` that returns the set. Slot values and role aliases are the two tables in the spec's section "The palette"; `name = "Black Metal (Bathory)"`. Build `rgb` with `lib.fromHexString`.

- [ ] **Step 3: Wire it into `flake.nix`**

`palette = import ./palette.nix { inherit (nixpkgs) lib; };` in the `let`. Add `palette` to `specialArgs` and `extraSpecialArgs` of `mkHost`, `mkDarwin` and `paul@devpod`, next to `catppuccin`, which stays for now. Add the output `lib.palette = palette;`.

- [ ] **Step 4: Check**

Run: `nix eval --raw .#lib.palette.hex.alert` → `#e78a53`
Run: `nix eval --raw .#lib.palette.rgb.warn` → `251;203;151`
Run: `nix eval --raw .#lib.palette.accent` → `c1c1c1`
Run: `nix eval --raw .#lib.palette.muted` → `333333`

- [ ] **Step 5: Commit**

`feat(theme): add the Black Metal (Bathory) palette`

### Task N2: kitty, fish, fzf, bat, delta, fastfetch

**Files:**
- Modify: `home/program-configs/shared/kitty.nix`, `fish.nix`, `git.nix`, `fastfetch.nix`, `theming.nix`

**Interfaces:**
- Consumes: `palette` from Task N1.

- [ ] **Step 1: See the tests fail**

Run: `nix eval --raw "$P.programs.kitty.settings.background"` → error, attribute missing.

- [ ] **Step 2: Switch the ports off**

In `shared/theming.nix` set `catppuccin.{kitty,fish,fzf,bat,delta,eza}.enable = false`.

- [ ] **Step 3: kitty**

`background` bg, `foreground` fg, `cursor` fg, `cursor_text_color` bg, `selection_background` line, `selection_foreground` fg, `url_color` dim, `active_border_color` accent, `inactive_border_color` surface, `active_tab_foreground` onAccent, `active_tab_background` accent, `inactive_tab_foreground` dim, `inactive_tab_background` panel, `tab_bar_background` bg. ANSI colors: `color0` base00, `color1` base08, `color2` base0B, `color3` base0A, `color4` base0D, `color5` base0E, `color6` base0C, `color7` base05, `color8` muted, `color9`–`color14` repeat `color1`–`color6`, `color15` base07.

- [ ] **Step 4: fish, fzf, bat, delta**

fish, as `set -g fish_color_*` lines in `interactiveShellInit`: `normal` fg, `command` fg, `keyword` base0E, `quote` base0B, `redirection` base0C, `end` base0E, `error` base08, `param` dim, `option` dim, `comment` muted, `autosuggestion` muted, `operator` base0C, `escape` base0C, `selection` and `search_match` with `--background=` surface, `fish_pager_color_description` dim, `fish_pager_color_progress` dim, `fish_pager_color_selected_background` `--background=` surface.

fzf, in `programs.fzf.colors`: `bg` bg, `bg+` surface, `fg` and `fg+` fg, `hl` and `hl+` warn, `info` dim, `prompt` fg, `pointer` fg, `marker` warn, `spinner` dim, `header` base08, `border` line.

bat: `programs.bat.config.theme = "base16"`.

delta, in `programs.delta.options`: `syntax-theme = "base16"`, `minus-style` base08 on panel, `plus-style` base0B on panel, `minus-emph-style` base08 on surface, `plus-emph-style` base0B on surface, `line-numbers-minus-style` base08, `line-numbers-plus-style` base0B, `file-style` fg bold.

- [ ] **Step 5: fastfetch**

Replace the three literal bindings with `sys = "38;2;${palette.rgb.base0B}"`, `hw = "38;2;${palette.rgb.base0A}"`, `dim = "38;2;${palette.rgb.dim}"`, and rename their uses.

- [ ] **Step 6: Check**

Run: `nix eval --raw "$P.programs.kitty.settings.background"` → `#000000`
Run: `nix eval --raw "$P.programs.kitty.settings.color1"` → `#5f8787`
Run: `nix eval --raw "$P.programs.bat.config.theme"` → `base16`
Run: `nix eval --raw "$P.programs.fzf.colors.\"bg+\""` → `#222222`
Run: `nix eval --json "$P.programs.fastfetch.settings" | grep -c '38;2;251;203;151'` → at least `1`
Run: `nix eval --raw "$P.programs.fish.interactiveShellInit" | grep -c 'fish_color_autosuggestion 333333'` → `1`
Run: `./palette-check.sh home/program-configs/shared/{kitty,fish,git,fastfetch}.nix` → `clean`

- [ ] **Step 7: Commit**

`feat(theme): color the terminal tools from the palette`

### Task N3: starship

**Files:**
- Modify: `home/program-configs/shared/starship.nix`, `theming.nix`

- [ ] **Step 1: See the test fail**

Run: `nix eval --raw "$P.programs.starship.settings.palettes.scheme.dir"` → error.

- [ ] **Step 2: Own palette with role names**

`catppuccin.starship.enable = false`. `settings.palette = "scheme"` and `settings.palettes.scheme`: `on` onAccent, `text` fg, `dir` accent, `git` base08, `lang` dim, `took` alert, `clock` surface, `fail` alert, `vi` base08.
Rename in every style string and separator: `base` → `on`, `teal` → `dir`, `green` → `git`, `mauve` → `lang`, `peach` → `took`, `surface1` → `clock`. The prompt character: success `text`, error `fail`, vim command mode `vi`.

- [ ] **Step 3: Check**

Run: `nix eval --raw "$P.programs.starship.settings.palettes.scheme.dir"` → `#c1c1c1`
Run: `nix eval --json "$P.programs.starship.settings" | grep -oE 'teal|mauve|peach|surface1|fg:base' | sort -u` → no output

- [ ] **Step 4: Commit**

`feat(starship): name the prompt's colors by role`

### Task N4: tmux

**Files:**
- Modify: `home/program-configs/shared/tmux.nix`, `theming.nix`, `flake.nix`, `flake.lock`

- [ ] **Step 1: Add the plugin source**

Do not use `pkgs.tmuxPlugins.catppuccin`: nixpkgs has 2.1.3, older than the build the module ships today, and it lacks the fix for tmux 3.7 and later. Add the flake input `catppuccin-tmux = { url = "github:catppuccin/tmux"; flake = false; }`, pass it through `extraSpecialArgs` of all three home-manager setups, and build the plugin in `tmux.nix` with `pkgs.tmuxPlugins.mkTmuxPlugin { pluginName = "catppuccin"; version = "unstable"; src = catppuccin-tmux; }`. Lock it to the revision the module uses today (read it from the module's sources) so the status line is compared like for like. Confirm that `themes/catppuccin_mocha_tmux.conf` in that source sets its colors with `set -ogq`.

- [ ] **Step 2: Load the plugin without the module**

`catppuccin.tmux.enable = false`. `programs.tmux.plugins = [{ plugin = <the plugin>; extraConfig = …; }]`. The `extraConfig` holds, in this order: one `set -g @thm_<name> "<color>"` line per entry below, then the block that is in `catppuccin.tmux.extraConfig` today.

| `@thm_` | Palette | `@thm_` | Palette |
|---|---|---|---|
| `bg`, `crust` | bg | `sky`, `lavender`, `subtext_1` | base09 |
| `fg` | fg | `blue`, `sapphire`, `overlay_1` | base0D |
| `mantle` | panel | `mauve`, `pink`, `rosewater`, `flamingo`, `subtext_0`, `overlay_2` | dim |
| `surface_0` | surface | `red`, `maroon`, `peach` | alert |
| `surface_1` | line | `yellow` | warn |
| `surface_2`, `overlay_0` | base0F | `green`, `teal` | base08 |

- [ ] **Step 3: Move the accent off teal**

Four places use teal as the accent; each becomes the text color: `@catppuccin_session_color`, the `bg=` in `status-left`, `@catppuccin_window_current_background`, and the attached session's name in `@catppuccin_session_text`. Update the comments that say "teal" or "Mocha".

- [ ] **Step 4: Check against a real tmux server**

Build the config: `nix build "$P.xdg.configFile.\"tmux/tmux.conf\".source" -o /tmp/tmux-conf --max-jobs 1 --cores 28` (use the attribute home-manager writes the file under if it differs).
Run: `tmux -L palette-test -f /tmp/tmux-conf new-session -d && tmux -L palette-test display -p '#{E:status-left} #{E:status-right} #{E:window-status-current-format}' > /tmp/tmux-status; tmux -L palette-test kill-server`
Expected: `/tmp/tmux-status` is not empty, contains `#c1c1c1` and `#fbcb97`, and `./palette-check.sh /tmp/tmux-status` prints `clean`.

- [ ] **Step 5: Commit**

`feat(tmux): color the status line from the palette`

### Task N5: Neovim

**Files:**
- Modify: `home/program-configs/shared/neovim.nix`, `theming.nix`

- [ ] **Step 1: See the test fail**

Run: `nix eval --raw "$P.programs.neovim.initLua" | grep -c 'base16-colorscheme'` → `0` (use the attribute that holds the generated Lua if `initLua` is not it).

- [ ] **Step 2: Replace the colorscheme**

`catppuccin.nvim.enable = false` and remove `catppuccin.nvim.settings.transparent_background` (line 937). Add `base16-nvim` to `plugins`. In `initLua`, before the plugin setups, call `require("base16-colorscheme").setup({ … })` with `base00`–`base0F` from `palette.hex`, except `base03`, which is `palette.hex.muted`. After it, clear the background of `Normal` and `NormalNC`, plus any group that would otherwise draw a solid block over the terminal's transparent ground. lualine gets `theme = "base16"`.

- [ ] **Step 3: Check in a headless Neovim**

Build `"$P.programs.neovim.finalPackage"` to `/tmp/nvim-pkg` and the generated `init.lua` to `/tmp/nvim-init` (both with `--max-jobs 1 --cores 28`).
Run: `/tmp/nvim-pkg/bin/nvim --headless -u /tmp/nvim-init +'lua io.write(string.format("%06x %s", vim.api.nvim_get_hl(0, {name="Comment"}).fg, tostring(vim.api.nvim_get_hl(0, {name="Normal"}).bg)))' +qa`
Expected: `333333 nil`, and no error on stderr.

- [ ] **Step 4: Commit**

`feat(neovim): use base16-nvim with the palette`

### Task N6: GTK, icons, cursor

**Files:**
- Modify: `home/program-configs/linux/theming.nix`

- [ ] **Step 1: See the tests fail**

Run: `nix eval --raw "$P.gtk.theme.name"` → `catppuccin-mocha-teal-standard`

- [ ] **Step 2: Switch the ports off**

In the file's `catppuccin` block: `cursors.enable = false`, `gtk.icon.enable = false`.

- [ ] **Step 3: Cursor**

`home.pointerCursor.package = pkgs.catppuccin-cursors.mochaDark`, `name = "catppuccin-mocha-dark-cursors"`; size, `gtk.enable` and `hyprcursor.enable` stay. Build the package and check that `share/icons/catppuccin-mocha-dark-cursors/manifest.hl` exists. If it does not, keep today's `overrideAttrs` that builds one variant with `just`, applied to `pkgs.catppuccin-cursors` instead of the module's source.

- [ ] **Step 4: Icons and GTK**

`gtk.iconTheme = { name = "Papirus-Dark"; package = pkgs.papirus-icon-theme.override { color = "grey"; }; }`.
`gtk.theme = { name = "adw-gtk3-dark"; package = pkgs.adw-gtk3; }`.
One string of `@define-color` lines, built from the palette, used for both `gtk.gtk3.extraCss` and `gtk.gtk4.extraCss`. It keeps the names of today's block:

| Names | Palette |
|---|---|
| `accent_color`, `accent_bg_color` | accent |
| `destructive_color`, `destructive_bg_color`, `error_color`, `error_bg_color` | alert |
| `warning_color`, `warning_bg_color` | warn |
| `success_color`, `success_bg_color` | ok |
| every `*_fg_color` of the four groups above | onAccent |
| `window_bg_color`, `view_bg_color`, `headerbar_bg_color`, `headerbar_backdrop_color` | bg |
| `sidebar_bg_color`, `sidebar_backdrop_color`, `dialog_bg_color` | panel |
| `card_bg_color`, `popover_bg_color`, `thumbnail_bg_color` | surface |
| `window_fg_color`, `view_fg_color`, `headerbar_fg_color`, `sidebar_fg_color`, `card_fg_color`, `dialog_fg_color`, `popover_fg_color`, `thumbnail_fg_color` | fg |

Update the file's comments; none may mention Catppuccin except the cursor's.

- [ ] **Step 5: Check**

Run: `nix eval --raw "$P.gtk.theme.name"` → `adw-gtk3-dark`
Run: `nix eval --raw "$P.gtk.iconTheme.name"` → `Papirus-Dark`
Run: `nix eval --raw "$P.gtk.gtk4.extraCss" | grep -c '@define-color window_bg_color #000000;'` → `1`
Run: `nix eval --raw "$P.gtk.gtk3.extraCss" | ./palette-check.sh /dev/stdin` → `clean`
Run: `nix eval --raw "$P.home.pointerCursor.name"` → `catppuccin-mocha-dark-cursors`

- [ ] **Step 6: Commit**

`feat(theme): color GTK from the palette`

### Task N7: Qt

**Files:**
- Modify: `home/program-configs/linux/theming.nix`, `home/program-configs/linux/hyprland.nix:290`

- [ ] **Step 1: See the test fail**

Run: `nix eval --raw "$P.qt.qt6ctSettings.Appearance.style"` → error.

- [ ] **Step 2: Fusion with a generated color scheme**

`catppuccin.kvantum.enable = false`; remove `qt.style` and the `QT_STYLE_OVERRIDE=kvantum` export. Write a qt6ct color scheme file with `pkgs.writeText`: a `[ColorScheme]` section with `active_colors`, `inactive_colors` and `disabled_colors`. Take the number and order of roles from `share/qt6ct/colors/darker.conf` in `pkgs.qt6Packages.qt6ct`. Values as `#ffRRGGBB`:

| Role | Palette | Role | Palette |
|---|---|---|---|
| WindowText, Text, ButtonText, BrightText, ToolTipText | fg | Highlight | accent |
| Window, Base, Dark, Shadow | bg | HighlightedText | onAccent |
| AlternateBase, Mid | panel | Link | warn |
| Button, ToolTipBase | surface | LinkVisited | alert |
| Midlight | line | PlaceholderText | base0D |
| Light | base0F | any role not listed | fg |

In `disabled_colors` the five text roles are base0F. Set `qt.qt6ctSettings.Appearance` to `style = "Fusion"`, `custom_palette = true`, `color_scheme_path` = the file; `icon_theme` stays. If home-manager has `qt.qt5ctSettings`, set the same there.

- [ ] **Step 3: Check**

Run: `nix eval --raw "$P.qt.qt6ctSettings.Appearance.style"` → `Fusion`
Run: `grep -c kvantum home/program-configs/linux/hyprland.nix home/program-configs/linux/theming.nix` → `0` for both
Build the scheme file and compare `awk -F, '/_colors=/{print NF}'` with the same command on `darker.conf` → the same three numbers.

- [ ] **Step 4: Commit**

`feat(theme): replace Kvantum with a qt6ct color scheme`

### Task N8: Hyprland, hyprlock, the accent seeds, askpass, console, macOS border

**Files:**
- Modify: `home/program-configs/linux/hyprland.nix:3-5,165-166`, `hyprlock.nix`, `quickshell.nix:7-12`, `common/sudo.nix`, `hosts/macbook/yabai.nix:188-191`, `home/program-configs/linux/theming.nix`
- Modify: the `common/` module that fits the virtual console best (none sets `console` today)

**Interfaces:**
- Consumes: `~/.config/rofi/zen.rasi` from Task D2.

- [ ] **Step 1: See the tests fail**

Run: `nix eval --raw "$P.programs.hyprlock.settings.\"\$accent\""` → `rgb(94e2d5)`

- [ ] **Step 2: Hyprland**

The three `let` bindings go: `teal` → `palette.accent`, `crust` → `palette.bg`, `surface` → `palette.line`. The comment above `col` says that Quickshell sends the border color again at runtime and that this value is the fallback. Remove `catppuccin.hyprland.enable` and `catppuccin.hyprlock.enable` together with the module in Task N11, not here.

- [ ] **Step 3: hyprlock, seeds, yabai**

hyprlock: `$accent` accent, background `color` bg, `inner_color` panel, `font_color` fg, `check_color` base09, `fail_color` alert, the two `rgb(a6adc8)` labels dim, the `rgb(cdd6f4)` label fg. The comment at `$accent` no longer says teal.
`quickshell.nix`: the three teal values in the seed files become `palette.accent`.
`yabai.nix` (the JankyBorders block): `active_color = "0xff${palette.accent}"`, a solid color in place of the gradient, and `inactive_color = "0xaa${palette.line}"`; drop the two Catppuccin comments. The file takes `palette` as an argument.
Console: `catppuccin.tty.enable = false` in the NixOS-level Catppuccin block (`common/sddm.nix`), and `console.colors` as sixteen bare hex values in the same order as kitty's `color0`–`color15` in Task N2.

- [ ] **Step 4: askpass**

`common/sudo.nix`: both references to `catppuccin-zen.rasi` become `zen.rasi`. The fallback theme's colors: `bg` bg with alpha `eb`, `line` surface, `fg` fg, `fg-dim` base09, `fg-muted` base0D, `accent` accent, and any further Mocha value in that block by the same roles as Task D2's table.

- [ ] **Step 5: Check**

Run: `nix eval --raw "$P.programs.hyprlock.settings.\"\$accent\""` → `rgb(c1c1c1)`
Run: `nix eval --raw "$P.wayland.windowManager.hyprland.settings.config.general.col.active_border"` → `rgb(c1c1c1)`
Run: `./palette-check.sh home/program-configs/linux/{hyprland,hyprlock,quickshell}.nix common/sudo.nix hosts/macbook/yabai.nix` → `clean`
Run: `grep -rn 'catppuccin-zen' common home hosts` → no output
Run: `nix eval --raw .#darwinConfigurations.macbook.system.drvPath` → a store path
Run: `nix eval --json .#nixosConfigurations.desktop.config.console.colors` → sixteen values, the first `"000000"`, the second `"5f8787"`

- [ ] **Step 6: Commit**

`feat(theme): color Hyprland, hyprlock, askpass, console and the macOS border from the palette`

### Task N9: SDDM

**Files:**
- Modify: `common/sddm.nix`

- [ ] **Step 1: Record what the module sets today**

Run: `nix eval --json .#nixosConfigurations.desktop.config.services.displayManager.sddm.theme` and read the installed theme's `theme.conf` under `/run/current-system/sw/share/sddm/themes/<that name>/`. Font, font size and background settings must come out the same.

- [ ] **Step 2: Recolor the nixpkgs theme**

`catppuccin.sddm.enable = false`. Build `pkgs.catppuccin-sddm.override { flavor = "mocha"; accent = "teal"; … }` with the settings from Step 1, and add a `postInstall` that replaces every Mocha hex value in the theme's `.qml`, `.conf` and `.svg` files, case-insensitively. Table: teal → accent; red, maroon → alert; peach, yellow → warn; green → ok; text → fg; subtext0, subtext1, overlay2 → dim; overlay0, overlay1 → base0D; surface2 → base0F; surface1 → line; surface0 → surface; base, mantle, crust → bg; every other hue → dim. After the replacement the same `postInstall` greps those files for the 26 Mocha values and fails the build if one is left. Install the result with `environment.systemPackages` and set `services.displayManager.sddm.theme` to its directory name. The comment on `package` that names the Catppuccin theme stays true and stays.

- [ ] **Step 3: Check**

Build the theme derivation alone (find it in `config.environment.systemPackages` by `pname`), `--max-jobs 1 --cores 28`.
Run: `./palette-check.sh <result>/share/sddm/themes` → `clean`
Run: `grep -rc 'c1c1c1' <result>/share/sddm/themes --include=*.qml | grep -vc ':0$'` → at least `1`
Run: `diff <(grep -vE '#[0-9a-fA-F]{6}' /run/current-system/sw/share/sddm/themes/<name>/theme.conf) <(grep -vE '#[0-9a-fA-F]{6}' <result>/share/sddm/themes/<name>/theme.conf)` → no difference

- [ ] **Step 4: Commit**

`feat(sddm): recolor the login theme from the palette`

### Task N10: Thunderbird and Brave

**Files:**
- Modify: `home/program-configs/shared/thunderbird.nix`, `home/program-configs/linux/brave.nix:11`

- [ ] **Step 1: Thunderbird**

Remove `catppuccin.thunderbird.profile` and the `extensions.autoDisableScopes` setting with its comment. `"extensions.activeThemeID" = "thunderbird-compact-dark@mozilla.org"`. The header comment says Nix provides the client only. Set `catppuccin.thunderbird.enable = false` in `shared/theming.nix`.

- [ ] **Step 2: Brave**

Delete the Catppuccin theme extension's line.

- [ ] **Step 3: Check**

Run: `nix eval --raw "$P.programs.thunderbird.profiles.default.settings.\"extensions.activeThemeID\""` → `thunderbird-compact-dark@mozilla.org`
Run: `grep -ci catppuccin home/program-configs/shared/thunderbird.nix home/program-configs/linux/brave.nix` → `0` for both

- [ ] **Step 4: Commit**

`feat(theme): drop the Catppuccin themes of Thunderbird and Brave`

### Task N11: Remove the Catppuccin module

**Files:**
- Modify: `flake.nix`, `flake.lock`, `home/home-headless.nix:17`, `home/program-configs/linux/theming.nix`, `common/sddm.nix`
- Delete: `home/program-configs/shared/theming.nix`

- [ ] **Step 1: See the test fail**

Run: `grep -c '"catppuccin"' flake.lock` → at least `1`

- [ ] **Step 2: Remove it**

Delete `shared/theming.nix` and its import. Remove the `catppuccin` blocks in `linux/theming.nix` and `common/sddm.nix`, the module imports, the flake input, and `catppuccin` from the `outputs` arguments and every `specialArgs` and `extraSpecialArgs`. Run `nix flake lock`. Fix the comment in `fish.nix` that says bat and eza are themed by `autoEnable`.

- [ ] **Step 3: Check**

Run: `grep -c '"catppuccin"' flake.lock` → `0`
Run: `grep -rniE 'catppuccin' --include=*.nix .` → only the cursor package and its theme name (`linux/theming.nix`, `hyprland.nix`), the SDDM theme (`common/sddm.nix`) and the tmux plugin (`tmux.nix`, and its input in `flake.nix`)
Run: `./palette-check.sh flake.nix palette.nix home hosts common` → hits only in the SDDM substitution table
Run: `nix flake check` → passes (it evaluates both Linux hosts and the devpod configuration)
Run: `nix eval --raw .#darwinConfigurations.macbook.system.drvPath` → a store path

- [ ] **Step 4: Commit**

`chore(flake): remove the catppuccin input`

### Task N12: Build, prove the check, open the pull request

- [ ] **Step 1: Build against the dotfiles branch**

Run: `nix build "$P.home.activationPackage" -o /tmp/hm-new --override-input dotfiles path:$HOME/git/dotfiles -L --max-jobs 1 --cores 28` (use the dotfiles worktree's path if the branch lives in one), then the same for `.#nixosConfigurations.desktop.config.system.build.toplevel` to `/tmp/sys-new`.
Expected: both build.

- [ ] **Step 2: Search the built home files**

Run: `./palette-check.sh $(find -L /tmp/hm-new/home-files -maxdepth 1 -mindepth 1 ! -name .icons)`
Expected: `clean`, or hits only inside a third-party package that is linked in whole. A hit in a file this repo or the dotfiles write is a missed literal: fix it in the task that owns the file and rebuild. Name every third-party exception in the pull request.

- [ ] **Step 3: Prove that the search can fail**

In a throwaway worktree of `master` (`git worktree add --detach`), copy `palette-check.sh` in, build `home.activationPackage` there and run the same search.
Expected: exit 1 with hits in kitty, tmux, GTK and Quickshell files. Remove the worktree afterwards. Put both outputs in the pull request.

- [ ] **Step 4: Open the pull request**

Push the branch and open a pull request against `master`. Its description lists what could not be checked without the switch (everything under "by eye" in the spec) and links the dotfiles pull request. Do not merge it.

---

## Rollout

Each step needs its own go-ahead.

1. Merge the dotfiles pull request.
2. On this repo's branch: `nix flake update dotfiles`, commit `chore(flake): pin dotfiles to master after merging dotfiles#<n>`, rebuild as in Task N12 without the override.
3. Optional live check of the shell before the switch: start a second Quickshell from the dotfiles checkout for a few seconds (`qs -p ~/git/dotfiles/.config/quickshell`), read its log for QML errors, stop it. It draws a second frame on screen while it runs and rewrites the accent files.
4. Merge this repo's pull request.
5. `nixos-rebuild switch` on the desktop. If the shell does not come up: `sudo nixos-rebuild switch --rollback`.
6. Restart what keeps its old colors: `tmux kill-server`, kitty windows, Neovim, GTK and Qt apps, Thunderbird, Brave, Quickshell. Log out once to drop the old `QT_STYLE_OVERRIDE`.
7. Look at the list under "How it is checked" in the spec. The login screen can be previewed without logging out: `sddm-greeter-qt6 --test-mode --theme /run/current-system/sw/share/sddm/themes/<name>`.
8. Delete the branches and worktrees in both repositories.
