# Module: terminal

The terminal layer of Nova: prompt, system summary and audio visualiser.
kitty belongs to the core layer because Nova's keybinds launch it.

## Parts

- **Prompt** (`starship`): the prompt configuration shipped by this module.
- **Summary** (`fastfetch`): `~/.config/fastfetch/config.jsonc`. A compact
  summary (OS, kernel, CPU, GPU, window manager, uptime, memory, root disk),
  each line with an icon and a coloured label, beside the Nova logo, drawn in its
  two blues with block characters so it shows in any terminal. It fits
  80 columns and shows no user name, host name or IP address, and reads no
  network.
- **Visualiser** (`nova-cava`): `~/.local/bin/nova-cava` starts `cava` in
  Nova's colours. It joins `~/.config/cava/nova-base.ini`, the colour fragment
  `~/.config/cava/colors` and your `user.ini` into
  `~/.cache/nova/cava/config`, then runs `cava` with it. Extra arguments go to
  `cava`. `nova-cava --print-config` prints the result without running `cava`.

## Overriding cava settings

Put your own settings in `~/.config/cava/user.ini`, using normal cava
sections and keys. It is applied last, so your values win. Your own
`~/.config/cava/config` is never touched; `nova-cava` changes nothing under
`~/.config`.

## Requirements

`starship`, `fastfetch`, `cava` (0.10 or newer).
