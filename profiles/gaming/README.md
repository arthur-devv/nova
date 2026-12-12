# Profile: gaming (optional)

Machine-specific rules for a gaming desktop. Install with
`./install.sh --profile gaming` (combine with `--modules …` as usual). Every
file here is layered over the core install; Hyprland loads
`~/.config/hypr/profile.d/*.lua` in name order and skips a broken file with a
message instead of failing.

| File | What it does |
|---|---|
| `profile.d/10-gaming-workspace.lua` | sends game launchers, emulators and Steam/Proton games to workspace 6, quietly, keeping their fullscreen requests. Edit `gaming_classes` for your own library |
| `profile.d/20-cloud-gaming-sdr.lua` | keeps Amazon Luna in a Chrome window in SDR rather than automatic HDR when fullscreen |
| `~/.local/bin/ps5-audio`, `ps5-audio.service` | loops a console's analogue line-in into the desktop audio output through PipeWire |

**Hardware-specific:** `ps5-audio` matches the capture device
`alsa_input.pci-0000_0a_00.4.analog-stereo`. Find yours with
`pactl list short sources` and edit the script before enabling the service
(`systemctl --user enable --now ps5-audio.service`). Requires `pipewire-pulse`
(provides `pactl`).
