#!/usr/bin/env python3
"""Resolve the current PC-control screen, including PS5 mode."""
import json, os, subprocess, sys
from pathlib import Path


def display_serials():
    """This machine's PC screens, main first, from displays.json.

    displays.json is machine data ({"main": "<serial>", "secondary": "<serial>"})
    and is never committed. Missing or unreadable means none are configured.
    """
    root = Path(os.environ.get('AURORA_CONFIG_ROOT') or Path.home() / '.config/hypr')
    try:
        data = json.loads((root / 'displays.json').read_text())
    except (OSError, ValueError):
        return '', ''
    if not isinstance(data, dict):
        return '', ''
    return str(data.get('main') or '').strip(), str(data.get('secondary') or '').strip()


monitors = json.loads(subprocess.check_output(['hyprctl', 'monitors', '-j'], text=True))
chosen = None
if chosen is None:
    try:
        status = json.loads(subprocess.check_output(['quickshell', '-p', str(Path.home() / '.config/hypr/scripts/quickshell/Shell.qml'), 'ipc', 'call', 'bar-display', 'status'], text=True, stderr=subprocess.DEVNULL, timeout=2))
        chosen = next((m for m in monitors if m['name'] == status.get('screen')), None)
    except (OSError, ValueError, subprocess.SubprocessError):
        pass
if chosen is None:
    try:
        state = json.loads((Path(os.environ.get('XDG_RUNTIME_DIR', '/run/user/' + str(os.getuid()))) / 'quickshell/workspace-follow.json').read_text())
        if state.get('instance') == os.environ.get('HYPRLAND_INSTANCE_SIGNATURE'):
            chosen = next((m for m in monitors if m.get('serial') == state.get('serial')), None)
    except (OSError, ValueError):
        pass
chosen = chosen or next((m for serial in display_serials() if serial for m in monitors if m.get('serial') == serial), next(iter(sorted(monitors, key=lambda m: m['name'])), None))
if chosen is None:
    sys.exit(1)
if '--focus' in sys.argv:
    sys.exit(subprocess.call(['hyprctl', 'dispatch', 'focusmonitor', chosen['name']]))
print(chosen['name'])
