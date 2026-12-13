# Installation

## Requirements

Arch Linux with a working Hyprland (Lua configuration) and Quickshell 0.3 or
newer. The installer checks for these and reports anything missing; it never
installs packages itself. The full list, with the command each check looks for,
is in [packages/dependencies.tsv](../packages/dependencies.tsv):

| Layer | Packages |
| --- | --- |
| core | hyprland, quickshell, python, jq, inotify-tools, awww, kitty, wl-clipboard, cliphist, hypridle, swayosd, playerctl, brightnessctl, grim, slurp, xdg-user-dirs, libnotify, qt5ct, qt6ct, libpulse, networkmanager, bluez-utils, papirus-icon-theme, inter-font, ttf-jetbrains-mono-nerd |
| optional | ddcutil (external monitor brightness), github-cli (update checks from GitHub), matugen-bin, satty (screenshot annotation) |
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
systemctl --user enable --now nova-status.service nova-settings-watch.service nova-character.service nova-health.timer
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

How releases are numbered and published is described in
[releasing.md](releasing.md).

## Removing

Disable the services above, then delete the files listed as NEW in your
install's plan, or restore a backup from
`~/.local/state/nova/install-backups/`. Your settings in `~/.config/nova/` are
only removed if you delete them.

## Calendar

The built-in calendar works without an account or network. Local events live
in `$XDG_DATA_HOME/nova/calendar/events.sqlite3` (by default under
`~/.local/share`). Back up this file separately from settings. Local events
use the computer's local time and span one day. Repeating events skip dates
that don't exist, such as 31 February. Editing or deleting affects the series.
Reminders use notify-send while the Nova shell is running. All-day events
start at midnight.

Google Calendar and .ics transfer are optional. Install Zenity and Python's
virtual environment tools, then run these commands as your regular user.

```sh
python3 -m venv ~/.local/share/quickshell-gcal/venv
~/.local/share/quickshell-gcal/venv/bin/python -m pip install icalendar recurring-ical-events
```

In **Calendar → Settings**, choose **Manage Google** and use a private iCal
link for read-only access. Keep that link private. Google events are cached
separately and never written back. Use **Refresh** after connecting.
**Import .ics** and **Export .ics** transfer local events. Import supports
single-day events and simple daily, weekly, monthly and yearly repeats.
Unsupported rules and duplicate identifiers are skipped. Export requires a
new filename. This is a transfer of the supported event fields, not a backup
of an external calendar.
