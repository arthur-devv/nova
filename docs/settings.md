# Nova settings file

Nova keeps your settings in one JSON file. The Settings app edits it; you can
also edit it by hand — `nova-settings check` validates it and
`nova-settings-watch` applies changes automatically.

Useful commands:

```sh
nova-settings check               # validate your settings file
nova-settings get general.workspaceCount
nova-default-settings print       # Nova's default settings
nova-default-settings table       # the default key bindings as a table
nova-settings migrate             # convert an older (version 1) settings file
```

If the file is broken, Nova uses the last settings that were valid (or the
defaults) and tells you; nothing in the file is ever executed except the
start-up commands and `exec` key bindings you wrote.

## Format (version 2)
Location: `${XDG_CONFIG_HOME:-$HOME/.config}/nova/settings.json` (UTF-8 JSON
object). Unknown keys at any level are **preserved** on rewrite and reported as
warnings, never errors.

| Key | Type and rule | Default |
|---|---|---|
| `version` | integer, must be `2` | `2` |
| `general.workspaceCount` | integer 1–20 | `5` |
| `general.showGuideAtStartup` | boolean | `true` |
| `general.showHelpButton` | boolean | `true` |
| `interface.scale` | number 0.5–3.0 (one decimal place is enough) | `1.0` |
| `wallpaper.folder` | string; absolute path or starting with `~/`; no NUL | `"~/Pictures/Wallpapers"` |
| `keyboard.layouts` | list of 1–8 XKB layout names, each `^[a-z]{2,8}(\([a-z0-9_-]+\))?$` | `["us"]` |
| `keyboard.options` | list of XKB options, each `^[a-z0-9_]+:[a-z0-9_]+$` | `[]` |
| `updates.source` | string, may be empty | `""` |
| `updates.channel` | one of `stable`, `testing` | `"stable"` |
| `keybindings.mainModifier` | one of `SUPER`, `ALT`, `CTRL` | `"SUPER"` |
| `keybindings.list` | list of key bindings (below), max 500 | `[]` |
| `startup` | list of start-up entries (below), max 100 | `[]` |
| `monitors` | list of monitor entries (below), max 16 | `[]` |

**Key binding**: `{ "modifiers": [..], "key": str, "action": str, "argument": str, "flags": [..] }`
- `modifiers`: subset of `MAIN`, `SUPER`, `ALT`, `CTRL`, `SHIFT` (`MAIN` means `keybindings.mainModifier`); no duplicates.
- `key`: non-empty, no whitespace, at most 64 characters (key names like `Return`, `XF86AudioRaiseVolume`, `mouse:272`, `code:10`).
- `action`: Hyprland dispatcher name, `^[a-z][a-z0-9_]*$`.
- `argument`: string, may be empty, no newline or NUL, at most 1024 characters.
- `flags`: subset of `repeat` (`e`), `locked` (`l`), `release` (`r`), `mouse` (`m`), `nonConsuming` (`n`).
- Two bindings with the same modifiers set and key are a validation error.

**Start-up entry**: `{ "command": str, "shell": bool }` — `command` non-empty,
no NUL or newline, at most 4096 characters; `shell: true` means it is run
through `sh -c` (user-authored), `false` means split into words with `shlex`.

**Monitor entry**: `{ "match": {"name": str} | {"description": str}, "mode": {"width": int, "height": int, "refresh": number} | "preferred", "position": {"x": int, "y": int} | "auto", "scale": number 0.25–4, "transform": int 0–7, "enabled": bool }`
- Exactly one of `match.name` / `match.description`. Defaults: mode `"preferred"`, position `"auto"`, scale `1`, transform `0`, enabled `true`.
- Width and height 1–16384, refresh 1–1000.

