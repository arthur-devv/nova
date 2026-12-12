#!/usr/bin/env bash
set -euo pipefail
shell_path="$HOME/.config/hypr/scripts/quickshell/Shell.qml"
timeout 3s quickshell -p "$shell_path" ipc call desktop-health recoverBar
sleep 1
screen=$(timeout 3s quickshell -p "$shell_path" ipc call bar-display status | python3 -c 'import json,sys; print(json.load(sys.stdin)["screen"])')
timeout 3s hyprctl layers -j | python3 -c 'import json,sys; d=json.load(sys.stdin); layers=d.get(sys.argv[1],{}).get("levels",{}); sys.exit(0 if any(l.get("namespace")=="qs-topbar" and l.get("w",0)>0 and l.get("h",0)>0 for v in layers.values() for l in v) else 1)' "$screen"
