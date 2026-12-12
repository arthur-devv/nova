import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"

// The layer-shell window (CR-014 B2): overlay layer, no keyboard focus,
// no exclusive zone, input only on the visible cards.
PanelWindow {
    id: win
    required property var popups

    screen: popups.targetScreen
    color: "transparent"
    anchors { top: true; right: true }
    margins { top: popups.marginTop; right: popups.marginRight }
    implicitWidth: stack.width
    implicitHeight: Math.max(1, stack.height)
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: popups.windowSpec.namespace
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // Union of the visible cards (the gaps between them stay click-through).
    mask: Region { regions: inputRegions.objects }
    Instantiator {
        id: inputRegions
        model: popups.inputRects
        delegate: Region {
            required property var modelData
            x: modelData.x
            y: modelData.y
            width: modelData.width
            height: modelData.height
        }
    }

    NotificationStack { id: stack; popups: win.popups }
}
