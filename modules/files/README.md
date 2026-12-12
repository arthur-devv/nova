# Module: files (Aurora Files)

Nova's file-manager experience.

- `~/.local/bin/files`: GNOME Files launcher, bound to `Super+E`
- `~/.local/bin/aurora-dolphin`: Dolphin with the Files appearance profile.
  `org.kde.dolphin.desktop` overrides the system launcher to use it.
- `~/.local/share/dolphin/*.py`: window title, recent-file sync, sidebar status
- `~/.config/files-appearance/`: an isolated Qt/KDE configuration used only by
  the file manager
- `FilesModern` icon theme: symlinks into the system Adwaita theme
- `files-recents.{path,service}`, `files-sidebar.{service,timer}`: user services
- `src/filesrecent`, `src/filesmedia`: KIO worker and thumbnailer sources. They
  build the plugins loaded from `~/.local/lib/files/plugins/kf6/`. The installed
  binaries were verified byte-identical to builds of these sources.

Requires: `dolphin`, `nautilus`, `adwaita-icon-theme`, KDE Frameworks 6 (KIO) and
`cmake` to build the plugins.
