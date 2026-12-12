# Packages

`dependencies.tsv` lists what Nova needs, layer by layer. `install.sh` checks
each entry and reports anything missing with its package name, but never
installs packages itself. Install what it reports with `pacman`, or with an
AUR helper for the AUR ones (`matugen-bin`, and `swayosd-git` if you prefer it to
the official `swayosd` package; either provides `swayosd-server`).
