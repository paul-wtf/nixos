# Black Metal (Bathory) from one palette file

## Intent

Every host is themed with Catppuccin Mocha today. Most of it comes from the
`catppuccin/nix` module; the rest is Mocha hex values written by hand in this
repo and in the dotfiles. The desktop's main monitor is an OLED, and Mocha's
ground (`#1e1e2e`) keeps every pixel lit.

This change moves all hosts to Black Metal (Bathory), a base16 scheme on a
`#000000` ground, and puts the colors in one file. Changing the scheme later
then means editing that file and the dotfiles files that repeat its values:
`Theme.qml`, `zen.rasi`, `MangoHud.conf`, `presets.conf` and the alert hue in
`accent.js`.

## Goals

- All four configurations use Bathory: `desktop`, `laptop`, `macbook` and
  `paul@devpod`.
- One `palette.nix` holds the sixteen base16 colors and a few named roles.
  Every color in this repo is read from it.
- The `catppuccin` flake input is gone.
- The Quickshell shell and rofi use the same colors, with a fixed accent.

## Non-goals

- Discord. Its theme is set inside the app, outside this repo.
- Brave's own chrome. The Catppuccin theme extension is removed and Brave falls
  back to its default dark theme. A black toolbar is a later step.
- Thunderbird beyond its built-in dark theme.
- A replacement for the Markdown style of `gh` and the Foliate theme. Both came
  from the `catppuccin/nix` module and go with it.
- The dotfiles files that no Nix host uses (`alacritty`, `starship.toml`,
  `kitty.conf`, `tmux.conf`, `hypr/mocha.conf`, `hypr/hyprqt6engine.conf`, the
  SDDM snippet). They stay Mocha.
- The wallpaper picture. Its grey-violet dusk stays; only the color of its lit
  tower windows changes, see below.
- `background_opacity` in kitty stays at 0.92. With it the terminal ground is
  not fully off; changing that is a separate decision.
- Renaming the hue-named properties in Quickshell's `Theme.qml` (`clrMauve`,
  `clrSky` and so on). They keep their names and get new values, see below.

## Anti-goals

- No Stylix and no other theming framework.
- No color written as a literal in an app's Nix file. A literal outside
  `palette.nix` is a bug, with two exceptions named below (the cursor theme and
  the recolored SDDM theme's substitution table).
- No change to layout, fonts, spacing or behavior. The tmux status line, the
  starship prompt and the shell keep their shape.

## Approaches

1. **Own palette file (chosen).** A plain attribute set, passed to every module
   the way `dotfiles` is passed today. Each app's config reads from it. This
   fits the repo: hyprlock, rofi, fastfetch, the libadwaita colors and the
   shell are already colored by hand. The cost is one mapping per app.
2. **Stylix.** It would cover GTK, Qt, kitty and Neovim without hand-written
   mappings. It also wants to own fonts, cursor and wallpaper, and it would
   fight the hand-built tmux status line, starship prompt, hyprlock and rofi
   themes, each of which would need its target switched off. It reaches neither
   Quickshell nor yabai.
3. **Keep the Catppuccin module and override colors per app.** The module has
   no palette override, so this only works for the few ports that accept one.

## The palette

`palette.nix` at the repo root, imported once in `flake.nix` and handed to all
modules as the argument `palette`.

| Slot | Value | Slot | Value |
|---|---|---|---|
| base00 | `000000` | base08 | `5f8787` |
| base01 | `121212` | base09 | `aaaaaa` |
| base02 | `222222` | base0A | `e78a53` |
| base03 | `333333` | base0B | `fbcb97` |
| base04 | `999999` | base0C | `aaaaaa` |
| base05 | `c1c1c1` | base0D | `888888` |
| base06 | `999999` | base0E | `999999` |
| base07 | `c1c1c1` | base0F | `444444` |

Roles, each an alias of a slot:

| Role | Slot | Used for |
|---|---|---|
| `bg` | base00 | ground |
| `panel` | base01 | popups, dialogs, status lines |
| `surface` | base02 | cards, hover and selection fills |
| `line` | base03 | borders |
| `muted` | base03 | comments, autosuggestions, line numbers |
| `dim` | base04 | secondary text |
| `fg` | base05 | text |
| `accent` | base05 | the one highlight color of the desktop |
| `onAccent` | base00 | text on an accent fill |
| `alert` | base0A | errors and critical states outside the terminal |
| `warn` | base0B | warnings outside the terminal |
| `ok` | base08 | good states outside the terminal |

The file also exposes `palette.hex.<name>` (with a leading `#`) and
`palette.rgb.<name>` (`"231;138;83"`, for escape sequences).

Three consequences of the scheme that are accepted as they are:

- **The terminal has no red or green.** base16 puts Bathory's teal in the red
  slot, peach in the green slot and orange in the yellow slot. Errors and
  removed diff lines are teal, added lines are peach.
- **The shell and the terminal disagree on alerts.** Outside the terminal an
  alert is orange (`alert`), because a dull teal does not read as one.
- **Comments are hard to read.** `muted` is `#333333` on black. It is a role of
  its own so that raising it is a one-line change.

## The accent

The shell takes its accent from the playing album cover today. With Bathory
this is switched off: the accent is `accent` (`#c1c1c1`) at all times. The
cover code stays in the dotfiles behind one switch in `Theme.qml`, so turning
it back on does not mean restoring deleted files.

## What changes in this repo

**Flake.** Remove the `catppuccin` input and every place it is passed on. Add
`palette` to `specialArgs` and `extraSpecialArgs` of all four configurations.
Add `catppuccin-tmux`, the source of the tmux plugin, as a non-flake input.

**Terminal and CLI** (all hosts):

- kitty: ground, text, cursor, selection, tab bar, borders and the sixteen ANSI
  colors in the standard base16 order.
- fish: the `fish_color_*` variables.
- starship: its own palette with role names (`dir`, `git`, `lang`, `took`,
  `clock`), and the style strings renamed to match. Directory block in
  `accent`, git in base08, language in `dim`, duration in `alert`, clock on
  `surface`.
- tmux: the Catppuccin tmux plugin stays as the engine of the status line,
  built from its upstream source. The nixpkgs package (2.1.3) is older than
  what the module ships today and lacks a fix for tmux 3.7 and later. The
  plugin's theme file sets every `@thm_*` color only if it is unset, so the
  config sets all of them from the palette first. Where the status line
  used teal as its accent it uses the text color instead, also in messages and
  the command prompt. The colors set for the module blocks now take effect,
  which they did not before.
- fzf: `programs.fzf.colors`.
- bat: the built-in `base16` theme, which follows the terminal's colors.
- delta: removed lines in base08 and added lines in base0B, both on `panel`.
- eza: nothing to set; it follows the terminal's colors.
- Neovim: `base16-nvim`, set up with the sixteen slots. The background stays
  transparent as it is now. Some of the plugin's colors are replaced:
  - Fills for added and deleted lines are mixed from base0B and base08 into
    `bg`, because the plugin's own barely show. Changed lines are `surface`,
    the changed text in them `line`.
  - The selection and the selected completion are `line`. The selection and
    changed text also set `fg`, because comments have the same gray as `line`.
  - Warnings are base0A, the terminal's yellow slot.
- fastfetch: peach and orange keys, `dim` separators.

**Desktop** (Linux hosts):

- GTK 3 and 4: `adw-gtk3-dark` as the GTK 3 theme, and one block of named
  colors, generated from the palette, for both `gtk3.extraCss` and
  `gtk4.extraCss`. Windows, views and header bars are `bg`; sidebars and
  dialogs `panel`; cards and popovers `surface`.
- Qt: Kvantum goes, and with it the `QT_STYLE_OVERRIDE=kvantum` export in
  `hyprland.nix`. qt6ct stays as the platform theme, with the Fusion style and
  a color scheme file generated from the palette. qt5ct gets the same scheme.
  Qt's Base role is `surface`, because Fusion draws empty checkboxes and fields
  invisibly on `bg`. Disabled text is base0D.
- Icons: Papirus-Dark with grey folders, from nixpkgs.
- Cursor: unchanged in look. The same cursor theme comes from nixpkgs
  (`catppuccin-cursors.mochaDark`) instead of the module. Its name keeps the
  word Catppuccin; the cursor itself is black with a white outline.
- SDDM: the Catppuccin SDDM theme from nixpkgs, recolored at build time by
  replacing each Mocha hex value with its Bathory counterpart. The build fails
  if one of the 26 Mocha values is left. A new color that is not from Mocha
  would pass.
- Hyprland: border and shadow colors from the palette.
- The Linux virtual console: `console.colors` from the palette. The module sets
  it to Mocha today, and removing the module would drop it without a trace.
- hyprlock: all colors from the palette; the fallback accent is `accent`. The
  check color is base08, because a gray one does not stand out from the accent.
- The seed files Quickshell's accent is written to (`quickshell.nix`).
- The sudo askpass dialog: its fallback colors, and the new name of the rofi
  theme file.
- Thunderbird: the built-in dark theme.
- Brave: the Catppuccin theme extension is removed.

**macOS:** the window border drawn by JankyBorders (`yabai.nix`). The focused
border is a solid `accent` instead of today's gradient, the other one `line`
with its alpha kept.

## What changes in the dotfiles

- `Theme.qml`: new values for every color. Ground, bar, panels and frame are
  `bg`; popups `panel`. The hue-named properties keep their names because
  about 150 places use them, and get the nearest Bathory color: red is
  `alert`, yellow and peach are `warn`, green and teal are base08, sky is
  `fg`, the rest are grays. A comment at the top of the block says that the
  names are slots, not hues.
- `Theme.qml`: the status lights for `info` are teal and those for `system` are
  `fg`. Other grays would look like the `neutral` lights.
- Lyrics: the current line is dimmed until its syllables are sung. The accent
  that marks the sung ones is now the text color.
- `Theme.qml`: a switch `coverAccent`, off. The accent is the new `clrAccent`.
- `CoverAccent.qml`: does nothing while the switch is off.
- `accent.js`: the hue that cover accents keep away from moves from Mocha's red
  to the orange, so the code is right if the switch is turned on again.
- Ten literal Mocha colors in `BarButton.qml`, `SearchItem.qml` and
  `SearchResults.qml` become `Theme` references: six hex values and four
  written as `Qt.rgba`. One of the four passes 0 to 255 where QML expects 0 to
  1 and is fixed on the way. The tile behind a search icon is `surface`.
- The wallpaper's tower windows are tinted with the accent today. A gray
  accent would turn them gray, so they get a color of their own,
  `Theme.wallpaperLight`, the orange.
- MangoHud: `MangoHud.conf` and `presets.conf`, which the desktop links in.
- rofi: `catppuccin-zen.rasi` is renamed to `zen.rasi` and gets the Bathory
  colors. `config.rasi`, `launcher.rasi` and `scripts/powermenu.sh` follow. The
  current window in the window list is bold, because the accent no longer
  marks it.

The dotfiles repeat the palette by hand, because they also run without Nix.

## Order and rollout

1. Dotfiles pull request.
2. This repo's pull request, with the `dotfiles` input pinned to the merged
   dotfiles commit.
3. `nixos-rebuild switch` on the desktop. The other hosts follow on their next
   rebuild.

Merging, pinning and switching each need the owner's go-ahead.

## How it is checked

- `nix flake check` evaluates both Linux hosts and the devpod configuration;
  the macbook is evaluated separately.
- The desktop system builds against the dotfiles branch.
- A script searches the generated home files for the Mocha hex values. On
  `master` it finds them; on the branch it finds none in any file this repo or
  the dotfiles write. Third-party packages that are linked in whole are not
  part of the search: the tmux plugin ships its Mocha theme file, and the
  cursor theme is kept on purpose. The same search runs over the dotfiles'
  `quickshell`, `rofi` and `MangoHud` directories.
- After the switch, by eye: kitty, tmux, the prompt, Neovim, a GTK 3 app, a
  libadwaita app, a Qt app, rofi, the lock screen, the shell with music
  playing (the accent must stay gray), and the login screen.

Colors are expected to need a second pass after the first look. The mapping
above is the starting point, and the roles exist so that a correction is one
line.

## Decisions

Made by the owner, after comparing the candidates side by side in a preview:

- **Bathory.** The other candidates were Black Metal (Gorgoroth), whose code
  colors are too close to tell apart, a mix of Black Metal's grays with Ayu's
  hues, Ayu Dark on a black ground, Ayu Dark, Vesper, Flexoki Dark and Modus
  Vivendi.
- **An own palette file**, not Stylix.
- **No cover accent.** Hues taken from album covers did not look right next to
  Bathory's orange and peach.

Made in this design and open to correction on the first look:

- The fixed accent is the text gray, so the desktop has no accent color of its
  own. Orange or peach would mean changing the `accent` role here, and
  `clrAccent` in `Theme.qml` and the accent in `zen.rasi` in the dotfiles. The
  role alone is not enough: the shell overwrites the accent of the window
  border, rofi, hyprlock and rishot while it runs.
- Alerts are orange and warnings peach, because the scheme has no red.
- Qt moves from Kvantum to Fusion with a generated color scheme. Recoloring
  the Kvantum theme's SVGs was the alternative; it is fragile, because the SVGs
  contain shades that are in no palette.
- The SDDM theme is recolored by substitution instead of replaced, which keeps
  its layout.
- The cursor stays as it is.
- Folder icons are grey.
- The wallpaper's tower windows are lit in orange.
- The tmux status line keeps the Catppuccin plugin as its engine. Rewriting
  the status line in plain tmux options was the alternative; it would be the
  larger change for the same picture.

## Left to the builder

- The exact `fish_color_*`, fzf, delta and kitty tab values, within the roles
  above.
- The highlight overrides that keep Neovim's background transparent.
- The order and count of color roles in the qt6ct scheme file; take them from
  a scheme that ships with qt6ct.
- The SDDM substitution table, read from the installed theme.
