#!/usr/bin/env bash
# Real-Process smoke test (Q-level, extra to AT-09/AT-12): runs the editor inside `quickshell`
# against the real back end with a temporary HOME; checks load and save end to end.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
qs="$root/home/.config/hypr/scripts/quickshell"
inbox=/mission/inbox
lib="$inbox"; [ -f "$lib/novasettings.py" ] || lib="$root/home/.local/lib/nova"
ref() { if [ -e "$inbox/$1" ]; then echo "$inbox/$1"; else echo "$qs/$2/$1"; fi; }
stage=$(mktemp -d); trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/shell/premium" "$stage/shell/settings" "$stage/home"
s="$stage/shell"
cp "$here"/stubs/*.qml "$here"/stubs/aurora-theme.json "$s/"
for f in MenuTheme NovaScale NovaColors; do cp "$(ref $f.qml .)" "$s/$f.qml"; done
cp "$(ref NovaThemeLogic.js .)" "$s/"
for f in Panel PanelButton; do cp "$(ref $f.qml premium)" "$s/premium/$f.qml"; done
cp "$qs"/settings/SettingsPopup.qml "$qs"/settings/SettingsEditorLogic.js "$s/settings/"
cat > "$s/shell.qml" <<EOQ
import QtQuick
import Quickshell
import "settings"
ShellRoot {
    FloatingWindow {
        width: 880; height: 640; visible: true
        SettingsPopup {
            id: ed; anchors.fill: parent; backend: "$root/home/.local/bin/nova-settings-edit"
            backendEnvironment: ({ NOVA_LIB_DIR: "$lib" })
            property int step: 0
            onDraftChanged: if (step === 0 && draft !== null && !loading) Qt.callLater(advance)
            onNoticeChanged: if (step === 1 && notice !== null) Qt.callLater(advance)
            function advance() {
                if (step === 0) { console.log("SMOKE loaded " + (draft !== null) + " dirty=" + dirty); step = 1
                    setValue("general.workspaceCount", 7); console.log("SMOKE dirty=" + dirty); save() }
                else if (step === 1) { console.log("SMOKE saved dirty=" + dirty + " notice=" + notice.text); Qt.quit() }
            }
        }
        Timer { interval: 3000; running: true; onTriggered: console.log("SMOKE state loading=" + ed.loading + " err=" + ed.loadError + " draft=" + (ed.draft !== null) + " jobcode=" + ed.children.length) }
        Timer { interval: 8000; running: true; onTriggered: { console.log("SMOKE timeout"); Qt.quit() } }
    }
}
EOQ
export HOME="$stage/home" XDG_CONFIG_HOME="$stage/home/.config" XDG_CACHE_HOME="$stage/home/.cache" XDG_STATE_HOME="$stage/home/.state"
export QT_QPA_PLATFORM=offscreen
out=$(timeout 60 quickshell -p "$s" 2>&1 || true)
echo "$out" | tail -30
echo "$out" | grep -q "SMOKE saved dirty=false notice=Saved"
grep -q '"workspaceCount": 7' "$XDG_CONFIG_HOME/nova/settings.json"
echo "smoke OK"
