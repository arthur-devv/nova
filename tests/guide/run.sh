#!/bin/bash
# Runs the CR-027 QML tests (AT-01..05, AT-08..13) headless, then the static
# QML check (AT-14 qmllint part). Python tests: python3 -B test_guide_helper.py
set -u
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
QTBIN=/usr/lib/qt6/bin
stage=$(mktemp -d /tmp/guide-stage.XXXXXX)
home=$(mktemp -d /tmp/guide-home.XXXXXX)
trap 'rm -rf "$stage" "$home"' EXIT

python3 -I "$here/gen_stage.py" "$stage" || exit 1

# Nothing in the test may see the real home or XDG folders.
env -i PATH="$PATH" HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_CACHE_HOME="$home/.cache" \
    XDG_STATE_HOME="$home/.local/state" XDG_DATA_HOME="$home/.local/share" \
    XDG_RUNTIME_DIR="$home/run" QT_QPA_PLATFORM=offscreen \
    "$QTBIN/qmltestrunner" -import "$stage" -input "$stage/tests" "$@"
status=$?

# AT-14: qmllint must report no errors.
if [ -x "$QTBIN/qmllint" ]; then
    out=$("$QTBIN/qmllint" -I "$stage" "$stage/guide/GuidePanel.qml" 2>&1)
    if echo "$out" | grep -q "^Error"; then
        echo "qmllint errors:"; echo "$out"; status=1
    else
        echo "qmllint: no errors"
    fi
fi
exit $status
