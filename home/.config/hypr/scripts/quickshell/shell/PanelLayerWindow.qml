import QtQuick
import "../" as Nova
import Quickshell
import Quickshell.Wayland

// The layer-shell window of the panel host. Kept in its own file because
// Quickshell refuses to compile any file that mentions PanelWindow when no
// layer-shell backend exists (headless tests use a plain window instead).
PanelWindow {
    id: win
    property var host: null
    property Component content: null

    // Polkit uses a normal window underneath the exclusive overlay.
    // Keep the page and its running action alive while authentication is open.
    readonly property string authAddress: host && host.open
        ? (Nova.WindowIndex.windows.find(w => w.app === "hyprpolkitagent")?.address ?? "") : ""
    onAuthAddressChanged: if (authAddress) Nova.WindowIndex.focus(authAddress)
    visible: host && host.open && !authAddress
    screen: host && host.bindWindowScreen ? host.chosenScreen : null
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: host ? host.windowNamespace : "nova-panel"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        Loader { anchors.fill: parent; sourceComponent: win.content }
}
