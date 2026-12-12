# Nova defaults

Portable defaults for the preference files the shell creates at runtime.
`install.sh` copies them into `~/.config/hypr/` only when a file is missing,
then applies the selected profile on top.

| File | Default source |
|---|---|
| `hypr/desktop-menu.json` | Fallbacks in `scripts/quickshell/UiPreferences.qml`. The dock is off because `aurora-appearance.py` always saves it as off. |
| `hypr/aurora-profiles.json` | `DEFAULT_PROFILES` in `aurora.py` and `aurora-recovery` |
| `hypr/aurora-appearance.json` | `templates/settings.conf.template` (rounding 12, border 1). The wallpaper is set per machine. |

`home/.config/hypr/default_settings.json` stays in its original place because the
shell reads it at runtime.
