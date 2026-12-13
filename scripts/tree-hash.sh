#!/usr/bin/env bash
# tree-hash.sh — print one hash for the repository's files as they are on disk
# (tracked and untracked, honouring .gitignore). ci.sh records it after a
# passing run so release.sh publish can skip a second run of the same files.
set -euo pipefail
cd "$(dirname "$0")/.."
idx=$(mktemp); trap 'rm -f "$idx"' EXIT
cp "$(git rev-parse --git-dir)/index" "$idx" 2>/dev/null || true
GIT_INDEX_FILE="$idx" git add -A . >/dev/null 2>&1
GIT_INDEX_FILE="$idx" git write-tree
