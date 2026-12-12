#!/usr/bin/env bash
# Compatibility wrapper for older Nova scripts (CR-011 B11).
#   qs_manager.sh open|toggle NAME [ARG]
#   qs_manager.sh close [all]
usage() {
    echo "usage: qs_manager.sh open|toggle NAME [ARG] | close [all]" >&2
    exit 2
}

case "${1-}" in
    open|toggle)
        { [ $# -ge 2 ] && [ $# -le 3 ]; } || usage
        exec nova panel "$@"
        ;;
    close)
        { [ $# -eq 1 ] || { [ $# -eq 2 ] && [ "$2" = all ]; }; } || usage
        exec nova panel close
        ;;
    *)
        usage
        ;;
esac
