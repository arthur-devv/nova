import QtQuick
import Quickshell
import Quickshell.Wayland

// The layer-shell window of the panel host. Kept in its own file because
// Quickshell refuses to compile any file that mentions PanelWindow when no
// layer-shell backend exists (headless tests use a plain window instead).
PanelWindow {
    id: win
    property var host: null
    property Component content: null

    visible: host ? host.open : false
    screen: host && host.bindWindowScreen ? host.chosenScreen : null
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: host ? host.windowNamespace : "nova-panel"
    WlrLayershell.keyboardFocus: host && host.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        Loader { anchors.fill: parent; sourceComponent: win.content }
}
