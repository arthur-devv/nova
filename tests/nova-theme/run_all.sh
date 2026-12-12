#!/usr/bin/env bash
# Run every CR-007 test (Python unit tests, then the QML tests inside Quickshell).
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
status=0
export QT_QPA_PLATFORM=offscreen PYTHONDONTWRITEBYTECODE=1
for t in test_novatheme.py test_qml.py; do
    python3 -W ignore -I "$here/$t" -v || status=1
done
exit $status
