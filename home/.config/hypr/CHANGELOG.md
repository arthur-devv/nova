# Nova release notes

## 2.2.1 — working tray menus

- Right-click a tray icon on the bottom bar to open that app's menu. It
  now opens in a Nova panel, including submenus. Before, nothing happened.

## 2.2.0 — Onyx theme, area screenshots and smoother menus

- Choose Onyx or Midnight in the wallpaper picker for a dark desktop with
  no logo. Onyx also turns the bottom bar and every menu black and charcoal,
  with Nova blue for the logo, active workspace, sliders and selections.
  Pick another wallpaper to get your usual colours back. High contrast
  keeps its own colours.
- Press Super+S and drag to capture any area, even across monitors. Nova
  saves the screenshot and copies it. Press Esc to cancel. The scratchpad
  moves to Super+Ctrl+S. If you already use Nova, your shortcuts stay as
  they are: add `nova-screenshot region` in Settings → Keyboard & shortcuts.
- Menus share the same spacing, hover and press effects, and open more
  smoothly. A thin activity line appears when something takes a moment.
  Reduced motion still turns the animation off.
- Selecting a sound output or microphone no longer pushes its name out of
  line, and every Audio effects band and button fits in the menu.
- Control Centre no longer repeats the music player. Playback controls
  remain in Sound and on the bottom bar.

## 2.1.0 — Nova Search, workspace previews and new wallpapers

- Open Nova Search from the bottom bar to find apps, windows, settings
  and files together. Filter results without retyping your query, browse
  recently modified files or convert units with a query like `12 mi to km`.
- Search inside text, Markdown, Word (.docx), OpenDocument (.odt) and PDF
  files in Documents and Desktop. The index stores file paths and search
  terms locally. PDF search uses Poppler's `pdftotext`. Clipboard history
  appears only when you explicitly search it with `clip`.
- Choose Charcoal, Orbit, Tide or Ember in the new wallpaper picker.
- Notifications appear at the bottom right with app icons. Click a card
  to switch to the sender's workspace when Nova finds its window.
- Hover over a workspace on the bottom bar to preview its windows.
- Panels, notifications and bar controls use smoother transitions that
  respect reduced motion.

## 2.0.0 — redesigned menus and faster brightness controls

- Click the larger Nova logo on the bottom bar to search apps, files and
  commands. Right-click it to open Control Centre. Super+D still opens search.
- Settings groups related pages together. Control Centre puts quick controls
  within reach and has a new More controls menu. Calendar, notifications,
  network settings and power controls share the new look.
- Sound puts devices first, with room for three rows above the volume and
  microphone sliders. Both mute buttons stay at the bottom.
- Brightness shows the last reading as soon as you reopen Control Centre.
  Dragging updates the slider immediately, and the final change still
  reaches your monitors if you close the menu.
- Clock keeps your timer running when you close the menu.
- System health counts only package downloads that Clean can remove.
  Choose Hide from bottom bar to hide the health icon, including critical
  warnings, while keeping checks and notifications active.
- Nova disables automatic HDR on its 8-bit display configuration to avoid
  colour banding and wide-gamut warnings in fullscreen apps.

## 1.8.0 — measured update progress and visible password prompts

- Settings steps aside for the Hyprland password dialog and returns to
  the same page after you approve or cancel.
- Software updates shows a percentage and matching progress bar for each
  measured stage. Downloads show transferred bytes, speed and time left
  when available. Open Show details to follow the log.
- Installation and Flatpak progress count completed items. A failed
  Flatpak update now reports an error and offers a retry.
- Old check warnings stay hidden during an update. An incomplete check
  no longer reports that everything is up to date.

## 1.7.1 — reliable installer checks and release verification

- CI installs JetBrains Mono Nerd Font, fixing the installer check that
  failed when the required terminal font was missing.
- CI reads Nova dependencies from packages/dependencies.tsv. A new check
  catches differences between the package list, workflow and installation
  guide. The guide now includes Satty for screenshot annotation.
- The release tool waits for GitHub CI to pass on the exact main commit
  before tagging. It waits again for the tag before publishing. Failed,
  cancelled, missing or timed-out runs stop publication.

## 1.7.0 — system health and software updates

- New Settings page, System health: how full each disk is, what can be freed
  (old package files, app caches, logs, Trash, unused packages) with a button
  for each, drive health and temperature, and background services that
  stopped. Fixes that need administrator rights ask for your password.
- New Settings page, Software updates: lists system, AUR and Flatpak updates
  and installs them with one button while showing progress. AUR packages
  update in a terminal. Closing Settings does not stop an update that is
  running. After a kernel update it reminds you to restart.
- The bar shows a small heart only when something needs attention; click it
  to open System health.
- An hourly check (`nova-health.timer`) sends a notification for new
  problems, and at most one update reminder a day. Turn it on with
  `systemctl --user enable --now nova-health.timer`.

## 1.6.0 — centred floating windows and account pictures

- Making a window float (Super+Shift+Space by default) now shrinks it to 60% by
  65% of the screen and centres it; the same keys put it back. A binding can
  set its own size with an argument such as `50 50`, or use `plain` for the
  old toggle.
- The lock screen shows your account picture (`~/.face`) in the circle above
  your name, and the login screen shows the picture of the chosen account.
  Without one, your initial is shown as before.

## 1.5.1 — summary order

- The terminal summary lists Disk above Memory.

## 1.5.0 — terminal look

- The terminal uses JetBrainsMono Nerd Font at a larger size (13). Install
  `ttf-jetbrains-mono-nerd`; the installer now checks for it. An existing
  kitty.conf you changed yourself is left alone.
- The terminal summary shows an icon and a coloured label on each line (OS,
  Kernel, CPU, GPU, WM, Uptime, Memory, Disk) beside the Nova logo.

## 1.4.0 — Nova logo in the terminal

- The terminal summary (fastfetch) now shows the Nova logo in its own blues
  instead of the distribution's logo. It is drawn with text characters, so it
  appears in any terminal.

## 1.3.0 — new lock and login screens

- The lock screen and the login screen have a new look: a large clock and the
  date, then a frosted card with your initial, your name and a rounded password
  field with an unlock button. The wallpaper fades into a soft wash of colour.
- Both screens fade in gently; Reduced Motion turns this off on the lock screen.
- The login screen now uses Inter, like the rest of Nova.

## 1.2.0 — quieter bar

- Hovering over items in the bar no longer pops up a label. Screen readers
  still announce each item's details.

## 1.1.0 — event names in the bar

- The bar's clock pill now names your current or next event where it used to
  say "Calendar", followed by when it is ("now", "in 25 min", "15:05").
  "Calendar" still shows when nothing else is planned for today.

## 1.0.0 — first stable release

- Create, edit and delete local calendar events offline. Choose Personal, Work
  or Study, add reminders and repeat events daily, weekly, monthly or yearly.
  Google Calendar is optional and read only. Calendar settings include .ics transfer.
- The bar shows current and upcoming events without account warnings. Music sits
  next to Calendar. The date and sliders open Control Centre together.
- Workspace clicks now use the installed Hyprland helper.
- Search opens as a centred field and animates to show up to five results at
  once. Scroll or use the keyboard for more. Reduced Motion is respected.
- The optional SDDM theme matches the default lock screen. The gaming profile
  keeps the Chrome YouTube app in SDR on fullscreen entry.

## 1.0.0-beta.1 — first public beta

Nova's first public release. Everything below works on a fresh installation;
please report anything that does not (see CONTRIBUTING.md in the repository).

### What is included
- **Bar** along the bottom of the main display: workspaces, Nova Character
  progress, media, a clock-and-agenda pill, system tray, keyboard layout,
  connection warnings, sound, battery, notifications, date and a
  control-centre button.
- **Panels** opened from the bar, key bindings or `nova panel open NAME`:
  control centre, launcher (applications, windows and settings in one
  search), notification centre, calendar and agenda, clock and timer, media
  and audio effects, sound devices, network (Wi-Fi, Bluetooth, Ethernet),
  battery and power profiles, clipboard history, window overview, workspace
  sessions, displays, screenshot review and the Guide.
- **Settings**: a settings app for everyday choices and an advanced editor for
  `~/.config/nova/settings.json` (workspaces, interface scale, wallpaper
  folder, keyboard layouts, key bindings, start-up programs, displays,
  updates). Changes are validated, compiled to Hyprland Lua and applied live.
- **Lock screen** (`nova-lock`) with PAM authentication, plus idle locking and
  screen blanking through hypridle.
- **Notifications** with popups, history, Do Not Disturb and quiet mode.
- **Theming** shared by the shell, GTK, Qt, kitty and the file manager, with
  Nova's own wallpapers. The wallpaper is restored at every sign-in.
- **Guide**: welcome page, key reference and optional update notices
  (update checks are off until you choose a source).
- **Installer** (`./install.sh`): dry run by default, backs up everything it
  replaces, never uses `sudo`, never installs packages and is idempotent.
- **Optional modules**: terminal (fastfetch and cava), file manager styling,
  and an SDDM login theme that you install separately with root rights
  (`system/sddm/README.md`).

### Requirements
Arch Linux, Hyprland 0.57 or newer with a Lua configuration, Quickshell 0.3,
Qt 6 and the packages listed in `docs/installation.md`.

### Known limitations
- Tested by the automated suite and in an isolated nested Hyprland session,
  not yet on many machines.
- Not yet tested on real hardware: laptop batteries, brightness keys and
  power profiles; Bluetooth pairing and Ethernet changes; switching Wi-Fi
  networks; audio with real devices; unlocking with a password on a real
  seat; the optional SDDM theme on a real greeter; larger multi-monitor and
  HiDPI set-ups; NVIDIA graphics.
- The bar appears on the main display only.
- Nova's user services start through `systemd --user`; sessions without a
  user manager need to start `nova-status` and `nova-settings-watch`
  themselves.
- Existing settings files keep their own start-up list; add
  `nova-wallpaper restore` to it to get the wallpaper restored at sign-in.
- If your Quickshell package was built against an older Qt, Quickshell prints
  a warning on start; rebuild the package to silence it.
