#!/usr/bin/env bash
exec python3 -I "$(dirname "${BASH_SOURCE[0]}")/player_control.py" "$@"
