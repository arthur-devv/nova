#!/usr/bin/env python3
"""Keep the PC's numbered workspaces on the screen selected by BarDisplay."""
import fcntl
import json
import os
from pathlib import Path
import re
import subprocess
import sys

BASE = [1, 2, 3, 4, 5, 6]
RUNTIME = Path(os.environ.get('XDG_RUNTIME_DIR', '/run/user/' + str(os.getuid()))) / 'quickshell'
STATE = RUNTIME / 'workspace-follow.json'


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


MAIN, SECONDARY = display_serials()
# Empty entries never match: some monitors report an empty serial.
PAIR = {s for s in (MAIN, SECONDARY) if s}


def query(kind):
    return json.loads(subprocess.check_output(['hyprctl', kind, '-j'], text=True, timeout=4))


def dispatch(commands):
    if not commands:
        return
    output = subprocess.check_output(['hyprctl', '--batch', ' ; '.join(commands)], text=True, timeout=8)
    errors = [line for line in output.splitlines() if line.strip() and line.strip() != 'ok']
    if errors:
        raise RuntimeError('; '.join(errors))


def read_state():
    try:
        data = json.loads(STATE.read_text())
        return data if data.get('instance') == os.environ.get('HYPRLAND_INSTANCE_SIGNATURE') else {}
    except (OSError, ValueError):
        return {}


def save_state(data):
    temp = STATE.with_suffix('.tmp')
    temp.write_text(json.dumps(data))
    os.replace(temp, STATE)


def reconcile(target_name):
    if not PAIR:
        raise RuntimeError('No PC displays configured in displays.json')
    monitors = query('monitors')
    target = next((m for m in monitors if m['name'] == target_name and m.get('serial') in PAIR), None)
    if not target:
        raise RuntimeError('Selected PC monitor is not connected')
    if not re.fullmatch(r'[A-Za-z0-9_-]+', target_name):
        raise RuntimeError('Invalid connector name')
    old = read_state()
    workspaces = query('workspaces')
    pair_names = {m['name'] for m in monitors if m.get('serial') in PAIR}
    # The user has exactly six travelling workspaces.
    managed = BASE.copy()
    focused = next((m for m in monitors if m.get('focused')), target)
    active = focused['activeWorkspace'].get('id')
    selected = active if active in managed else target['activeWorkspace'].get('id')
    if selected not in managed:
        selected = old.get('activeWorkspace', 1)
    if selected not in managed:
        selected = 1
    rules = {r['workspaceString']: r for r in query('workspacerules')}
    commands = []
    # A named empty workspace gives the other screen a stable place to remain.
    # It is intentionally not part of the travelling numbered-workspace set.
    for m in monitors:
        if m['name'] not in pair_names:
            continue
        parking = 'name:pc-input-idle' if m.get('serial') == MAIN else 'name:secondary-idle'
        desired = m['name'] != target_name
        rule = rules.get(parking, {})
        if rule.get('monitor') != m['name'] or rule.get('default', False) != desired:
            commands.append(f"keyword workspace {parking}, monitor:{m['name']}, persistent:true, default:{str(desired).lower()}")
    for wid in managed:
        rule = rules.get(str(wid), {})
        desired_default = wid == 1
        if rule.get('monitor') != target_name or rule.get('default', False) != desired_default or not rule.get('persistent'):
            commands.append(f"keyword workspace {wid}, monitor:{target_name}, persistent:true, default:{str(desired_default).lower()}")
    dispatch(commands)
    workspaces = query('workspaces')
    moving = [w for w in workspaces if w.get('id') in managed and w['monitor'] != target_name]
    # Show an empty parking workspace on the source before moving its last real one.
    commands = []
    for m in monitors:
        if m['name'] != target_name and m['name'] in pair_names and m['activeWorkspace'].get('id') in managed:
            parking = 'name:pc-input-idle' if m.get('serial') == MAIN else 'name:secondary-idle'
            commands.extend([f"dispatch focusmonitor {m['name']}", f'dispatch workspace {parking}'])
    commands.extend(f"dispatch moveworkspacetomonitor {w['id']} {target_name}" for w in moving)
    changed = old.get('monitor') != target_name or bool(moving)
    if changed or commands:
        commands.extend([f'dispatch focusmonitor {target_name}', f'dispatch workspace {selected}'])
    if old.get('monitor') != target_name:
        # Apps opened on the other screen between input switches must travel too.
        for client in query('clients'):
            if client.get('workspace', {}).get('name') in ('pc-input-idle', 'secondary-idle'):
                commands.insert(0, f"dispatch movetoworkspacesilent {selected},address:{client['address']}")
    dispatch(commands)
    remaining = [w['id'] for w in query('workspaces') if w.get('id') in managed and w['monitor'] != target_name]
    if remaining:
        raise RuntimeError(f'Workspaces did not move: {remaining}')
    save_state({'instance': os.environ.get('HYPRLAND_INSTANCE_SIGNATURE'), 'monitor': target_name,
                'serial': target['serial'], 'workspaces': managed, 'activeWorkspace': selected})
    if changed:
        print(json.dumps({'monitor': target_name, 'workspaces': managed, 'activeWorkspace': selected}), flush=True)


if __name__ == '__main__':
    RUNTIME.mkdir(parents=True, exist_ok=True)
    try:
        with (RUNTIME / 'workspace-follow.lock').open('w') as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            reconcile(sys.argv[1])
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError, IndexError) as error:
        print(f'Workspace follow: {error}', file=sys.stderr)
        sys.exit(1)
