# Nova login screen (SDDM theme)

An **optional** Nova-styled login screen for SDDM 0.21 with the Qt 6 greeter.
It is not part of Nova's standard install, which never needs root. Installing
the theme writes to system folders, so it needs root.

The sign-in screen matches Nova’s default lock screen. It bundles the charcoal
wallpaper so it works before your home directory is available. Changing your
desktop wallpaper does not change the system login background. Press Enter to
sign in or use the arrow in the password field. Session selection appears at
the bottom left when multiple sessions are installed.

## Preview (no root)

    system/sddm/install-sddm-theme.sh preview

Runs `sddm-greeter-qt6 --test-mode` with the theme from this repository. Exits
with 127 if the greeter is not installed.

## Install (root)

    system/sddm/install-sddm-theme.sh install            # dry run: lists what would change
    sudo system/sddm/install-sddm-theme.sh install --apply

This copies the theme to `/usr/share/sddm/themes/nova/` and writes
`/etc/sddm.conf.d/50-nova-theme.conf` (`[Theme]` / `Current=nova`). SDDM reads
drop-ins in name order and later values win. If another file already sets
`Current=`, the installer tells you and leaves that file alone.

## Remove

    sudo system/sddm/install-sddm-theme.sh uninstall --apply

This removes only the Nova theme folder and the drop-in it wrote. Run it
without `--apply` for a dry run.

## Switch back to another theme

Uninstall as above, or set `Current=<theme>` in a drop-in that sorts after
`50-nova-theme.conf` (for example `60-theme.conf`).

## Settings

Edit `theme.conf` in the theme folder: `background` (image inside the theme
folder), `clock24`, `allowManualUser`, `animations`, `typeface` and the
`color…` values (copied from Nova's palette).
