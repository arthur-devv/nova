# Security

## Reporting a vulnerability

On the project's GitHub page, open **Security → Report a vulnerability**. Keep
vulnerability details out of public issues and discussions.

Describe the Nova version (`~/.config/hypr/VERSION`), your Hyprland and
Quickshell versions and the affected component. Remove credentials, user names,
host names and personal paths before submitting.

## Supported versions

Security fixes target the `main` branch and the 1.0 beta series.

## Trust boundaries

- Nova runs entirely as your user. The installer never uses `sudo`; only the
  optional SDDM theme in `system/sddm/` writes system files, and only when you
  run its installer with root rights yourself.
- `~/.config/nova/settings.json` defines key bindings and start-up programs.
  Anything it names runs with your account's permissions, so keep the file
  under your control. Nova validates it and never passes its contents through
  a shell.
- The lock screen authenticates through PAM with your system's policy.
- Update checks are off by default. When you choose a source, Nova only reads
  release information from it; it never downloads or installs anything.
- Calendar sync, when you set it up, keeps its credentials in your home
  directory with user-only permissions.
