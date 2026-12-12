import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../"

Button {
    id: control
    MenuTheme { id: palette }
    property bool expanded: false
    property string label: "Details"
    property string section: ""
    implicitHeight: Math.max(32, caption.implicitHeight + 12)
    implicitWidth: caption.implicitWidth + 40
    padding: 6
    hoverEnabled: true
    opacity: enabled ? 1 : palette.disabledOpacity
    focusPolicy: Qt.StrongFocus
    Accessible.name: (expanded ? "Collapse " : "Expand ") + section + " details"
    Keys.onReturnPressed: if (enabled) clicked()
    Keys.onEnterPressed: if (enabled) clicked()
    contentItem: RowLayout {
        spacing: 6
        Text { id: caption; text: control.label; textFormat: Text.PlainText; font.family: UiPreferences.fontFamily; font.pixelSize: palette.typeDetail; font.letterSpacing: UiPreferences.letterSpacing; font.wordSpacing: UiPreferences.wordSpacing; color: control.hovered || control.visualFocus || control.expanded ? palette.text : palette.subtext0 }
        AuroraIcon {
            iconName: "bar-chevron-down"; colored: false
            Layout.preferredWidth: 16; Layout.preferredHeight: 16
            rotation: control.expanded ? 180 : 0
            Behavior on rotation { NumberAnimation { duration: UiPreferences.reducedMotion ? 0 : palette.motionFast; easing.type: Easing.OutCubic } }
        }
    }
    background: Rectangle {
        radius: palette.radiusControl
        color: palette.controlSurface(control.down,control.hovered,control.expanded,true)
        // The label and chevron remain visible; outline appears on interaction.
        border.width: control.visualFocus ? 2 : UiPreferences.highContrast || control.hovered || control.expanded ? 1 : 0
        border.color: control.visualFocus ? palette.focusRing : control.expanded ? Qt.alpha(palette.blue, 0.30) : palette.controlOutline
        Behavior on color { ColorAnimation { duration: UiPreferences.reducedMotion ? 0 : palette.motionFast } }
    }
}
