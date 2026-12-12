#!/usr/bin/env bash
# Runs the QML tests headless inside quickshell, in a staged copy of the shell folder.
set -u
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
python3 "$here/stage.py" "$tmp/shell" || exit 1
export QT_QPA_PLATFORM=offscreen HOME="$tmp/home" XDG_CACHE_HOME="$tmp/cache" XDG_CONFIG_HOME="$tmp/config" XDG_RUNTIME_DIR="$tmp/run"
mkdir -p "$HOME" "$XDG_CACHE_HOME" "$XDG_CONFIG_HOME" "$XDG_RUNTIME_DIR"; chmod 700 "$XDG_RUNTIME_DIR"
timeout 120 quickshell -p "$tmp/shell/harness.qml" --no-color 2>&1 | tee "$tmp/out.log" | grep -E "PASS|FAIL|TOTAL|WARN|ERROR|qml" 
grep -q "TOTAL .* failed=0" "$tmp/out.log" || exit 1
# AT-04: no console output may contain the planted password
if grep -q "PLANTED-7431" "$tmp/out.log"; then echo "FAIL AT-04 password in console output"; exit 1; fi
