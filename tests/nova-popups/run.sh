#!/usr/bin/env bash
# Runs the CR-014 tests: logic tests with qmltestrunner, integration tests
# inside Quickshell (QtQuick.Test cannot load Quickshell types).
set -u
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
shell_src=$repo/home/.config/hypr/scripts/quickshell
inbox=${INBOX:-/mission/inbox}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export QT_QPA_PLATFORM=offscreen
export XDG_CONFIG_HOME=$tmp/config XDG_CACHE_HOME=$tmp/cache HOME=$tmp/home
mkdir -p "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$HOME" "$tmp/qs/shell"

for f in NotificationApps.qml WindowIndex.qml HyprDispatch.qml NovaScale.qml NovaColors.qml NovaThemeLogic.js DesktopNavigation.qml; do
  if [ -f "$shell_src/$f" ]; then cp "$shell_src/$f" "$tmp/qs/"; else cp "$inbox/$f" "$tmp/qs/"; fi
done
if [ -f "$shell_src/shell/NotificationStore.qml" ]; then cp "$shell_src/shell/NotificationStore.qml" "$tmp/qs/shell/"
else cp "$inbox/NotificationStore.qml" "$tmp/qs/shell/"; fi
cp "$shell_src"/shell/Notification{Popups,Card,Stack,Window}.qml "$shell_src"/shell/NotificationPopupLogic.js "$tmp/qs/shell/"
mkdir -p "$tmp/qs/icons"
cp "$shell_src/icons/notifications-accent.svg" "$tmp/qs/icons/"
cp "$here"/*.qml "$tmp/qs/"

rc=0
/usr/lib/qt6/bin/qmltestrunner -input "$here/tst_logic.qml" -import "$shell_src/shell" 2>&1 | grep -v '^\*\*\*\*\*\*\*\*\*' ; [ "${PIPESTATUS[0]}" = 0 ] || rc=1
quickshell -p "$tmp/qs/tst_popups.qml" -n >"$tmp/log" 2>&1
qrc=$?
grep -E '^ *(DEBUG|.*qml).*(RESULT|SUMMARY)' "$tmp/log" | sed 's/\x1b\[[0-9;]*m//g' | sed 's/.*qml: //'
grep -E 'WARN|ERROR' "$tmp/log" | sed 's/\x1b\[[0-9;]*m//g' | grep -v 'built against Qt' | head -20
# AT-12 (second half): the planted strings must not appear anywhere in the log.
if grep -q 'PLANTED-' "$tmp/log" && grep -v 'RESULT' "$tmp/log" | grep -q 'PLANTED-'; then echo "RESULT AT-12 FAIL planted string found in output"; rc=1
else echo "RESULT AT-12b PASS log contains no planted string"; fi
[ "$qrc" = 0 ] || rc=1
exit $rc
