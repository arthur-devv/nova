import QtQuick
import QtQuick.Controls
ScrollBar {
    id: bar
    MenuTheme { id: palette }
    policy: ScrollBar.AsNeeded
    hoverEnabled: true
    x: orientation === Qt.Vertical && parent ? parent.width - width : 0
    implicitWidth: orientation === Qt.Vertical ? 12 : 48
    implicitHeight: orientation === Qt.Vertical ? 48 : 14
    minimumSize: 0.08
    padding: 4
    contentItem: Rectangle {
        implicitWidth: bar.orientation === Qt.Vertical ? 6 : 40
        implicitHeight: bar.orientation === Qt.Vertical ? 40 : 6
        radius: 3
        color: bar.pressed ? palette.text : bar.hovered ? palette.subtext0 : Qt.alpha(palette.subtext0, UiPreferences.highContrast ? 1 : bar.active ? 0.45 : 0.22)
        opacity: bar.size < 1 ? 1 : 0
        Behavior on color { ColorAnimation { duration: UiPreferences.reducedMotion ? 0 : palette.motionFast } }
    }
    background: Rectangle {
        radius: 5
        color: palette.mantle
        opacity: bar.size < 1 && (bar.hovered || bar.pressed || UiPreferences.highContrast) ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: UiPreferences.reducedMotion ? 0 : palette.motionFast } }
    }
}
