# Nova

[![CI](https://github.com/arthur-devv/nova/actions/workflows/ci.yml/badge.svg)](https://github.com/arthur-devv/nova/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/arthur-devv/nova?include_prereleases&label=release)](https://github.com/arthur-devv/nova/releases)
[![Licence: MIT](https://img.shields.io/badge/licence-MIT-blue)](LICENSE)

Nova is a calm, complete desktop for Arch Linux built on Hyprland and
Quickshell: a bottom bar, control centre, launcher, notification centre, lock
screen, settings app and Guide, with matching theming for GTK, Qt, kitty and
the file manager.

**[Nova 1.7.0](https://github.com/arthur-devv/nova/releases/tag/v1.7.0)** is the latest stable release.
Try it in a test account first and review the [hardware limitations](#hardware-limitations).

![Nova desktop with the bottom bar](docs/screenshots/desktop.png)

| | |
|---|---|
| ![Settings](docs/screenshots/settings.png) | ![Guide](docs/screenshots/guide.png) |
| ![Calendar](docs/screenshots/calendar.png) | ![Notification](docs/screenshots/notification.png) |
| ![Lock screen](docs/screenshots/lock-screen.png) | |

## Install

Requirements: Arch Linux, Hyprland 0.57 or newer (Lua configuration),
Quickshell 0.3 and the packages listed in
[docs/installation.md](docs/installation.md).

```sh
git clone https://github.com/arthur-devv/nova.git && cd nova
./install.sh                     # dry run: shows what would change
./install.sh --apply --live      # install into your home (backs up what it replaces)
systemctl --user daemon-reload
systemctl --user enable --now nova-status.service nova-settings-watch.service nova-character.service nova-health.timer
```

Then log out and choose Hyprland. The installer never installs packages,
never uses `sudo` and never reloads a running session. Updating, removing and
the optional login screen are covered in [docs/installation.md](docs/installation.md).

## First steps

The Guide opens when you first sign in (you can turn that off in it). The keys
you need first:

| Keys | Does |
| --- | --- |
| Super + Enter | terminal |
| Super + Space | launcher |
| Super + Q | close the window |
| Super + 1 … 9 | switch workspace |
| Super + , | settings |
| Super + L | lock the screen |
| Print | screenshot of the active monitor |

Every default binding is listed in
[home/.local/share/nova/keybindings.md](home/.local/share/nova/keybindings.md),
and all of them can be changed in Settings → Keyboard & shortcuts.

## Calendar

Click **Calendar** on the bottom bar, choose a date and select **+ New event**.
Personal, Work and Study calendars work offline. Select a local event to edit
or delete it. Changes to a repeating event apply to the entire series.
Local events stay on this computer. Google Calendar and iCalendar files are
[optional](docs/installation.md#calendar).

## Health and updates

Settings → **System health** shows how full your disks are, what you can
safely free (old package files, caches, logs, unused packages), drive health
and any background service that stopped. Settings → **Software updates**
lists and installs system, AUR and Flatpak updates. A heart appears on the
bar only when something needs attention. `nova-health check` prints the same
report in a terminal; `nova-health.timer` checks hourly and notifies you about
new problems.

## How Nova is configured

- Your settings live in `~/.config/nova/settings.json` (format described in
  [docs/settings.md](docs/settings.md)). The Settings app edits it; you can
  also edit it by hand. `nova-settings check` validates it.
- `nova-settings-watch` recompiles the settings into
  `~/.config/hypr/nova/settings.lua` whenever the file changes.
- `~/.config/hypr/hyprland.lua` loads, in order: Nova's base configuration,
  your compiled settings, optional profiles in `~/.config/hypr/profile.d/`,
  and finally `~/.config/hypr/user.lua` — put your own Hyprland Lua there.
- If your settings cannot be loaded, Nova starts with a minimal set of
  emergency key bindings (Super + Enter, Super + Q, Super + Shift + E) and tells
  you so.

## Layout

| Path | Contents |
| --- | --- |
| `home/` | files installed into your home directory |
| `modules/` | optional modules: `files` (file manager integration), `terminal` (prompt, fastfetch, visualiser) |
| `profiles/` | optional personal profiles layered on top (`gaming`) |
| `defaults/` | default preferences |
| `packages/` | dependency list checked by the installer |
| `scripts/` | installer, build, CI and checks |
| `tests/` | test suites |
| `docs/` | documentation and provenance records |

## Hardware limitations

Tested: the automated suite (unit, QML and installer tests on every change) and
a full session in an isolated nested Hyprland compositor (every panel, key
bindings, settings reload, notifications, wallpaper and lock screen).

Not yet tested on real hardware:

- laptop batteries, brightness keys and power-profile switching;
- Bluetooth pairing and Ethernet changes from the network panel (status
  reading was checked);
- switching Wi-Fi networks, and audio with real output devices;
- unlocking the lock screen with a password on a real seat;
- the optional SDDM login theme on a real greeter;
- multi-monitor and HiDPI set-ups beyond a single 1080p and a 2× scaled output;
- NVIDIA graphics.

Known behaviour: the bar appears on the main display only; sessions without
`systemd --user` must start `nova-status` and `nova-settings-watch`
themselves; settings files from before this release keep their own start-up
list (add `nova-wallpaper restore` to restore the wallpaper at sign-in). See
the [roadmap](ROADMAP.md) for what comes next.

## How this repository is built

Every file has a recorded origin in `docs/provenance/`:

- `originals.tsv` lists files written for Nova and carried over after review,
  with their exact SHA-256, plus the few third-party files and their licences.
- `CR-*.yml` records cover everything added since, including components rebuilt
  from written specifications by implementers who had no access to the code
  they replace.

`scripts/ci.sh` enforces this on every change, together with syntax checks,
unit and QML tests, an end-to-end install into a temporary home, and secret
scanning. Tests run in a clean environment and never touch your real settings.

## Development

```sh
scripts/ci.sh          # run every check whose tools are installed
./install.sh --help    # installer options (dry run by default)
```

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md), the [roadmap](ROADMAP.md) and the
[issues marked good first issue](https://github.com/arthur-devv/nova/labels/good%20first%20issue).
Questions are welcome in [Discussions](https://github.com/arthur-devv/nova/discussions);
security problems go through [SECURITY.md](SECURITY.md). Release notes are in
[home/.config/hypr/CHANGELOG.md](home/.config/hypr/CHANGELOG.md) (also shown
in Settings → About this desktop).

## Licence

Nova is released under the [MIT licence](LICENSE). Third-party files keep
their own licences and notices, listed in [NOTICE.md](NOTICE.md).
