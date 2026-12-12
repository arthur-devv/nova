#!/usr/bin/env bash
set -euo pipefail

QUIET_DIR="$HOME/.cache/quickshell/quiet-mode"
DND_DIR="$HOME/.cache/quickshell/dnd"
QUIET_STATE="$QUIET_DIR/state"
DND_STATE="$DND_DIR/state"
PREVIOUS_DND="$QUIET_DIR/previous-dnd"

mkdir -p "$QUIET_DIR" "$DND_DIR"
[[ -f "$QUIET_STATE" ]] || printf '0\n' > "$QUIET_STATE"
[[ -f "$DND_STATE" ]] || printf '0\n' > "$DND_STATE"

action="${1:-toggle}"
current="$(cat "$QUIET_STATE" 2>/dev/null || printf '0')"

if [[ "$action" == "status" ]]; then
    printf '%s\n' "$current"
    exit 0
fi

case "$action" in
    on) target="1" ;;
    off) target="0" ;;
    toggle) [[ "$current" == "1" ]] && target="0" || target="1" ;;
    *) printf 'Unknown Quiet Mode action\n' >&2; exit 2 ;;
esac
# Repeated requests preserve the notification setting saved on entry.
[[ "$current" == "$target" ]] && exit 0

if [[ "$target" == "1" ]]; then
    cat "$DND_STATE" > "$PREVIOUS_DND"
    printf '1\n' > "$DND_STATE"
    printf '1\n' > "$QUIET_STATE"
else
    previous="$(cat "$PREVIOUS_DND" 2>/dev/null || printf '0')"
    printf '%s\n' "$previous" > "$DND_STATE"
    printf '0\n' > "$QUIET_STATE"
    rm -f "$PREVIOUS_DND"
fi
