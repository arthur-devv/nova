#!/bin/sh
# Runs all CR-030 acceptance tests with fakes; never touches real tools.
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
env -i PATH=/usr/bin:/bin HOME="$tmp" python3 -I "$here/test_backends.py" -v
