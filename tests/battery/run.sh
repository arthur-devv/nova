#!/usr/bin/env bash
# Runs all CR-018 tests headless. Needs node and Qt's qmltestrunner.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
fx=$(mktemp -d)
trap 'rm -rf "$fx"' EXIT
rc=0
node --test "$here/logic.test.js" || rc=1
"$here/make_fixture.sh" "$fx/shell" || exit 1
cp "$here/tst_batterypanel.qml" "$fx/shell/"
QT_QPA_PLATFORM=offscreen XDG_CACHE_HOME="$fx/cache" XDG_CONFIG_HOME="$fx/config" HOME="$fx/home" \
  /usr/lib/qt6/bin/qmltestrunner -input "$fx/shell/tst_batterypanel.qml" -import "$fx/shell" || rc=1
exit $rc
