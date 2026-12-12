#!/usr/bin/env bash
# Runs the QML tests (AT-08..AT-15) headless against a staged copy of the shell tree.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
qs="$root/home/.config/hypr/scripts/quickshell"
inbox=/mission/inbox
[ -d "$inbox" ] || inbox=""
ref() {  # reference file: inbox first, repository copy otherwise
  if [ -n "$inbox" ] && [ -e "$inbox/$1" ]; then echo "$inbox/$1"; else echo "$qs/$2/$1"; fi
}
stage=$(mktemp -d); trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/premium" "$stage/settings"
cp -r "$here"/stubs/*.qml "$here"/stubs/aurora-theme.json "$here"/stubs/Quickshell "$stage/"
for f in MenuTheme NovaScale NovaColors; do cp "$(ref $f.qml .)" "$stage/$f.qml"; done
cp "$(ref NovaThemeLogic.js .)" "$stage/"
for f in Panel PanelButton; do cp "$(ref $f.qml premium)" "$stage/premium/$f.qml"; done
cp "$qs"/settings/SettingsPopup.qml "$qs"/settings/SettingsEditorLogic.js "$stage/settings/"
cat > "$stage/qmldir" <<'EOQ'
singleton NovaScale NovaScale.qml
singleton NovaColors NovaColors.qml
singleton UiPreferences UiPreferences.qml
singleton AuroraTheme AuroraTheme.qml
singleton DesktopNavigation DesktopNavigation.qml
MenuTheme MenuTheme.qml
AuroraIcon AuroraIcon.qml
AuroraStyle AuroraStyle.qml
AuroraToolTip AuroraToolTip.qml
singleton FakeBackend FakeBackend.qml
EOQ
cp "$here"/tst_settings_editor.qml "$stage/"
export QT_QPA_PLATFORM=offscreen QML_XHR_ALLOW_FILE_READ=1
export FAKE_BACKEND="$here/stubs/fake-backend" STAGE_DIR="$stage"
export XDG_CACHE_HOME="$stage/cache" XDG_CONFIG_HOME="$stage/config" HOME="$stage/home"
mkdir -p "$HOME"
exec /usr/lib/qt6/bin/qmltestrunner -input "$stage/tst_settings_editor.qml" -import "$stage" "$@"
