# Installation

## Requirements

Arch Linux with a working Hyprland (Lua configuration) and Quickshell 0.3 or
newer. The installer checks for these and reports anything missing; it never
installs packages itself. The full list, with the command each check looks for,
is in [packages/dependencies.tsv](../packages/dependencies.tsv):

| Layer | Packages |
| --- | --- |
| core | hyprland, quickshell, python, jq, inotify-tools, awww, kitty, wl-clipboard, cliphist, hypridle, swayosd, playerctl, brightnessctl, grim, slurp, xdg-user-dirs, libnotify, qt5ct, qt6ct, libpulse, networkmanager, bluez-utils, papirus-icon-theme, inter-font |
| optional | ddcutil (external monitor brightness), github-cli (update checks from GitHub), matugen-bin |
| module `files` | dolphin, nautilus, adwaita-icon-theme |
| module `terminal` | starship, fastfetch, cava |
| `--build` | gcc, cmake, pkgconf, wayland, libei, kio |

## Installing

`install.sh` is a dry run by default. It builds the complete result in a
private staging folder, prints the plan (NEW, UPDATE, SAME, KEEP) and changes
nothing until `--apply` is given.

```sh
./install.sh                                   # preview installing into $HOME
./install.sh --modules all                     # preview with every optional module
./install.sh --target /tmp/nova-test --apply   # install into a throwaway home
./install.sh --apply --live                    # install into your own home
./install.sh --apply --live --build            # also build the native plugins
```

What it does with your files:

- **Settings.** An existing `~/.config/nova/settings.json` is kept. An older
  Nova settings file (`~/.config/hypr/settings.json`) is migrated to the new
  format; the old file is left in place. Otherwise Nova's defaults are
  installed.
- **Generated files** (`~/.config/hypr/nova/*.lua`, `hypridle.conf`, GTK, Qt
  and kitty base files) carry a marker on their first line. A file without the
  marker is yours and is never overwritten.
- **Preferences** (`~/.config/hypr/*.json` preference files) are created once
  and then kept.
- **Everything replaced** is backed up first under
  `~/.local/state/nova/install-backups/<timestamp>/`.

Run `./install.sh --help` for every option.

## After installing

```sh
systemctl --user daemon-reload
systemctl --user enable --now nova-status.service nova-settings-watch.service nova-character.service
systemctl --user enable --now maintain.timer          # optional weekly housekeeping
```

With the `files` module also enable `files-recents.path` and
`files-sidebar.timer`. Then log out and choose Hyprland at the login screen.

On the first sign-in the Guide opens with the most useful keys
(<kbd>Super</kbd>+<kbd>Space</kbd> search, <kbd>Super</kbd>+<kbd>Return</kbd>
terminal, <kbd>Super</kbd>+<kbd>,</kbd> settings). You can turn that off in the
Guide itself.

### Optional: Nova login screen

A matching SDDM theme lives in `system/sddm/`. It is not installed by
`install.sh` because it writes to system folders and needs root; follow
[system/sddm/README.md](../system/sddm/README.md) to preview it without root
and install it if you like it.

## Updating

Pull the repository and run the installer again; the dry run shows exactly
what will change. Update checks inside Nova are off by default; choose an
update source in Settings → General to have the Guide report new releases
(Nova never downloads or installs anything by itself).

## Removing

Disable the services above, then delete the files listed as NEW in your
install's plan, or restore a backup from
`~/.local/state/nova/install-backups/`. Your settings in `~/.config/nova/` are
only removed if you delete them.
