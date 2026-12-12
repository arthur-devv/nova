#!/usr/bin/env bash
set -euo pipefail

FOCUS_DIR="$HOME/.cache/quickshell/focus-mode"
DND_DIR="$HOME/.cache/quickshell/dnd"
FOCUS_STATE="$FOCUS_DIR/state"
PREV_DND="$FOCUS_DIR/previous-dnd"
DND_STATE="$DND_DIR/state"

mkdir -p "$FOCUS_DIR" "$DND_DIR"
[[ -f "$FOCUS_STATE" ]] || echo 0 > "$FOCUS_STATE"
[[ -f "$DND_STATE" ]] || echo 0 > "$DND_STATE"

current="$(cat "$FOCUS_STATE" 2>/dev/null || echo 0)"

if [[ "$current" == "1" ]]; then
    previous="$(cat "$PREV_DND" 2>/dev/null || echo 0)"
    echo 0 > "$FOCUS_STATE"
    echo "$previous" > "$DND_STATE"
    rm -f "$PREV_DND"
else
    previous="$(cat "$DND_STATE" 2>/dev/null || echo 0)"
    echo "$previous" > "$PREV_DND"
    echo 1 > "$DND_STATE"
    echo 1 > "$FOCUS_STATE"

    # Remove open shell popups, then move attention to the main work workspace.
    "$HOME/.config/hypr/scripts/qs_manager.sh" close all >/dev/null 2>&1 || true
    "$HOME/.config/hypr/scripts/main-monitor.sh" --focus >/dev/null 2>&1 || true
    hyprctl dispatch workspace 1 >/dev/null 2>&1 || true
fi
