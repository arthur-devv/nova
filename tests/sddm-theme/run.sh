#!/usr/bin/env bash
# Runs the QML tests (Q) and the shell/static tests (U).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "$here/../.." && pwd)"
runner="${QMLTESTRUNNER:-/usr/lib/qt6/bin/qmltestrunner}"
[ -x "$runner" ] || runner="$(command -v qmltestrunner-qt6 || command -v qmltestrunner || true)"
[ -n "$runner" ] || { echo "qmltestrunner not found" >&2; exit 127; }
out="$(mktemp)"
trap 'rm -f "$out"' EXIT
rc=0
QT_QPA_PLATFORM=offscreen QT_QUICK_CONTROLS_STYLE=Basic \
  "$runner" -input "$here/tst_login.qml" 2>&1 | tee "$out" || rc=$?
if grep -E 'QWARN|ReferenceError|TypeError|is not defined|Unable to assign' "$out" | grep -v 'qt.qpa' >/dev/null; then
  echo "FAIL AT-01: warnings found in QML output" >&2
  rc=1
fi
python3 -I -m unittest discover -s "$here" -p 'test_*.py' -v || rc=1
exit "$rc"
