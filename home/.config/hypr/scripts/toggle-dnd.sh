#!/usr/bin/env bash
# Flip Nova's Do Not Disturb flag (read by AuroraControl.qml and QuietMode.qml).
set -euo pipefail
dir="${XDG_CACHE_HOME:-$HOME/.cache}/quickshell/dnd"
mkdir -p "$dir"
current="$(cat "$dir/state" 2>/dev/null || true)"
if [[ "$current" == "1" ]]; then next=0; else next=1; fi
tmp="$(mktemp "$dir/.state.XXXXXX")"
printf '%s\n' "$next" > "$tmp"
chmod 644 "$tmp"
mv -f "$tmp" "$dir/state"
