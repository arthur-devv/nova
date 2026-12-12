import QtQuick
import QtQuick.Window
import "shell"
// Window stand-in for headless runs (no layer-shell backend is available).
Window {
    id: win
    required property var popups
    visible: true
    color: "transparent"
    width: stack.width
    height: Math.max(1, stack.height)
    NotificationStack { id: stack; popups: win.popups }
    readonly property alias stack: stack
}
