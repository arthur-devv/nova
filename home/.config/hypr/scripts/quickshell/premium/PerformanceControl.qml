import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"

ControlCard {
    id: root
    title: "Performance"; iconName: "control-performance"
    compact: true; collapsible: true
    summary: busy ? "Applying…" : !loaded ? "Loading…" : !available ? "Unavailable" : choices.find(c=>c.name===currentProfile).label
    onErrorChanged: if (error) expanded = true
    property var profiles: []
    property string currentProfile: ""
    property bool loaded: false
    property string error: ""
    property bool changing: false
    readonly property bool busy: changing || writer.running
    readonly property bool available: profiles.length > 0 && currentProfile !== ""
    readonly property var choices: [
        { name: "power-saver", label: "Power saver" },
        { name: "balanced", label: "Balanced" },
        { name: "performance", label: "Performance" }
    ]
    readonly property string detail: error || (!loaded ? "Checking available modes…" : busy ? "Applying mode…" : !available ? "Performance control unavailable" : currentProfile === "performance" ? "Maximum speed" : currentProfile === "power-saver" ? "Lower energy use" : "Balanced speed and energy use")

    function parseState(text) {
        let found = [], active = "";
        for (let line of text.split("\n")) {
            let match = line.match(/^\s*(\*)?\s*(performance|balanced|power-saver):\s*$/);
            if (match) { found.push(match[2]); if (match[1]) active = match[2]; }
        }
        profiles = found; currentProfile = active; loaded = true;
    }
    function refresh() { if (!reader.running && !busy) reader.running = true; }
    function applyProfile(name) {
        if (busy || !available || profiles.indexOf(name) < 0 || currentProfile === name) return;
        error = ""; changing = true; writer.command = ["powerprofilesctl", "set", name]; writer.running = true;
    }
    Component.onCompleted: if (visible) refresh()
    onVisibleChanged: {if (visible) refresh(); else expanded = false;}
    Timer { interval: 5000; repeat: true; running: root.visible; onTriggered: root.refresh() }
    Process {
        id: reader
        command: ["env", "LC_ALL=C", "powerprofilesctl", "list"]
        stdout: StdioCollector { onStreamFinished: root.parseState(text) }
        onExited: (code, status) => { if (code !== 0) { root.profiles = []; root.currentProfile = ""; root.loaded = true; } }
    }
    Process {
        id: writer
        onExited: (code, status) => {
            root.changing = false;
            root.error = code === 0 ? "" : "Could not change performance mode. Try again.";
            Qt.callLater(() => root.refresh());
        }
    }
    details: ColumnLayout {
        Layout.fillWidth:true; spacing:8
    RowLayout {
        Layout.fillWidth: true; spacing: 8
        Repeater {
            model: root.choices
            PanelButton {
                required property var modelData
                objectName: "profile-" + modelData.name
                Layout.fillWidth: true; Layout.preferredWidth: 1
                motionDuration:150;label: modelData.label; selected: root.currentProfile === modelData.name
                enabled: root.available && !root.busy && root.profiles.indexOf(modelData.name) >= 0
                Accessible.name: label + (selected ? ", selected" : "")
                onClicked: root.applyProfile(modelData.name)
            }
        }
    }
    Text {
        objectName: "performanceStatus"
        Layout.fillWidth: true; text: root.detail; textFormat: Text.PlainText
        font.family: UiPreferences.fontFamily; font.pixelSize: root.theme.typeDetail
        color: root.error ? root.theme.red : root.theme.subtext0; wrapMode: Text.WordWrap
    }
    }
}
