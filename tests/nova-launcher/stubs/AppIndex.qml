pragma Singleton
import QtQuick
// Test double for applauncher/AppIndex.qml: no processes, counts refreshes.
QtObject {
    property var apps: []
    property bool loaded: true
    property bool failed: false
    property int refreshCount: 0
    function refresh() { refreshCount++; }
}
