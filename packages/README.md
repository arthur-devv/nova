# Packages

`dependencies.tsv` lists what Nova needs, layer by layer. `install.sh` checks
each entry and reports anything missing with its package name, but never
installs packages itself. Install what it reports with `pacman`, or with an
AUR helper for the AUR ones (`matugen-bin`, and `swayosd-git` if you prefer it to
the official `swayosd` package; either provides `swayosd-server`).

The list is the single source for every package name. GitHub Actions installs
its `core`, `files`, `terminal` and `build` layers with
`scripts/deps.py packages core files terminal build`, and `scripts/ci.sh` runs
`scripts/deps.py check`, which fails when the list is malformed or the table in
`docs/installation.md` no longer names the same packages. A new dependency is
therefore added in one place, plus its row in that table.
