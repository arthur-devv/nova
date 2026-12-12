#!/usr/bin/env bash
set -euo pipefail

DIR="$HOME/.cache/quickshell/now-task"
STATE="$DIR/state"
mkdir -p "$DIR"
[[ -f "$STATE" ]] || printf '%s\n' "SETUP" > "$STATE"

action="${1:-next}"

case "$action" in
  clear)
    printf '%s\n' "FREE" > "$STATE"
    ;;
  set)
    shift || true
    value="${*:-FREE}"
    printf '%s\n' "$value" > "$STATE"
    ;;
  next)
    current="$(cat "$STATE" 2>/dev/null || echo SETUP)"
    presets=("SETUP" "S&S" "MATHS" "CODING" "ADMIN" "GAMING" "FREE")
    next="${presets[0]}"
    found=0
    for i in "${!presets[@]}"; do
      if [[ "${presets[$i]}" == "$current" ]]; then
        next="${presets[$(( (i + 1) % ${#presets[@]} ))]}"
        found=1
        break
      fi
    done
    [[ "$found" -eq 1 ]] || next="S&S"
    printf '%s\n' "$next" > "$STATE"
    ;;
  *)
    echo "Usage: $0 {next|clear|set TEXT...}" >&2
    exit 2
    ;;
esac
