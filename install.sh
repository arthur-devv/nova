#!/usr/bin/env bash
# Nova installer. Dry run by default; nothing changes without --apply.
#
#   ./install.sh                                   preview installing Nova into $HOME
#   ./install.sh --modules all                     preview with every optional module
#   ./install.sh --target /tmp/nova-test --apply   install into a test home
#   ./install.sh --apply --live                    install into your own home
#
# Run ./install.sh --help for every option, and see docs/installation.md.
set -euo pipefail
command -v python3 >/dev/null || { echo "Nova needs python3 (pacman -S python)" >&2; exit 1; }
exec python3 -I "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/scripts/nova_install.py" "$@"
