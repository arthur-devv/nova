# Using your own wallpapers

Nova reads wallpapers from a folder on disk. Point it at your own collection
and pick images in Settings.

## Where Nova looks

The folder is stored as `wallpaper.folder` in `~/.config/nova/settings.json`;
the default is `~/Pictures/Wallpapers`. Nova scans that folder (including its
subfolders, up to 128 images) for files ending in `.png`, `.jpg`, `.jpeg` or
`.webp`. The Appearance page previews the first 24 of them in its picker.

To change the folder, open Settings → Advanced settings → General and edit the
"Wallpaper folder" field, or edit the settings file by hand:

```json
"wallpaper": {
  "folder": "~/Photos/walls"
}
```

`~` expands to your home directory. The change takes effect the next time the
wallpaper list is read; no restart is needed.

Nova's own wallpapers are ready-made image files in `assets/wallpapers/`.
At install time the installer copies them into your wallpaper folder, so they
appear in the same picker — but only when that folder is inside your home
directory. If a file with the same name already exists and differs from the
bundled one, your file is kept untouched. You can add or remove files in the
folder at any time.

## Supported formats and sign-in restore

Supported formats are PNG (`.png`), JPEG (`.jpg`, `.jpeg`) and WebP (`.webp`).
Other files in the folder are ignored.

When you pick a wallpaper, Nova copies it to the quickshell picker cache and
records its path in `~/.config/hypr/aurora-appearance.json`. At sign-in,
`nova-wallpaper restore` runs automatically: it waits for the awww daemon to
answer, then shows the saved wallpaper again. You can run the same command
yourself:

```sh
nova-wallpaper restore
```

## Terminal colours from the wallpaper

If the optional `matugen-bin` package is installed, Nova derives a terminal
colour palette from the current wallpaper whenever it changes, so terminal
colours follow the wallpaper. Without it, the wallpaper still works; terminals
just keep their regular Nova palette. `matugen-bin` is an AUR package and is
not required by the installer.
