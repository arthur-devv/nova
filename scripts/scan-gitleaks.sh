#!/usr/bin/env bash
# scan-gitleaks.sh — Gitleaks scan of this repository only.
#
# Complements scripts/scan-secrets.py. Gitleaks is not a Nova dependency and is
# never installed by Nova; point GITLEAKS at a binary, or install it under
# ~/.local/opt/gitleaks/<version>/ (see docs/security.md).
#
#   scripts/scan-gitleaks.sh            scan the working tree (files on disk)
#   scripts/scan-gitleaks.sh --history  also scan every commit (once history exists)
#
# Findings are always redacted. Exit status is non-zero when anything is found.
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GITLEAKS="${GITLEAKS:-$(command -v gitleaks || ls -d "$HOME"/.local/opt/gitleaks/*/gitleaks 2>/dev/null | sort -V | tail -1)}"
[[ -x "${GITLEAKS:-}" ]] || { echo "gitleaks not found (set GITLEAKS=/path/to/gitleaks)" >&2; exit 2; }

config=()
[[ -f "$REPO/.gitleaks.toml" ]] && config=(--config "$REPO/.gitleaks.toml")

echo "gitleaks $("$GITLEAKS" version) — working tree"
"$GITLEAKS" dir "$REPO" "${config[@]}" --redact --no-banner --verbose \
    --max-target-megabytes 20 2>&1 | grep -v '^\s*$' || status=$?

if [[ "${1:-}" == "--history" ]] && git -C "$REPO" rev-parse --verify HEAD >/dev/null 2>&1; then
    echo "gitleaks — commit history"
    "$GITLEAKS" git "$REPO" "${config[@]}" --redact --no-banner --verbose 2>&1 | grep -v '^\s*$' || status=$?
fi
exit "${status:-0}"
