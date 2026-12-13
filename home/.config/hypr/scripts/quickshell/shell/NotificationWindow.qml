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
    anchors { bottom: true; right: true }
    margins { bottom: popups.marginBottom; right: popups.marginRight }
    implicitWidth: stack.width
    implicitHeight: Math.max(1, stack.height)
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: popups.windowSpec.namespace
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // Union of the visible cards (the gaps between them stay click-through).
    component CardRegion: Region {
        required property int slot
        readonly property var rect: win.popups.inputRects[slot] || null
        x: rect ? rect.x : 0
        y: rect ? rect.y : 0
        width: rect ? rect.width : 0
        height: rect ? rect.height : 0
    }
    mask: Region {
        CardRegion { slot: 0 }
        CardRegion { slot: 1 }
        CardRegion { slot: 2 }
        CardRegion { slot: 3 }
    }

    NotificationStack { id: stack; popups: win.popups }
}
