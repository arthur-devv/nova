import QtQuick
import QtQuick.Controls

Button {
    id: control
    property real u: 1
    property bool primary: false
    property color fill: "#2c3039"
    property color fg: "#eef0f6"
    property color ring: "#9db2e0"
    property string fontName: "Inter"

    focusPolicy: Qt.StrongFocus
    font.family: fontName
    font.pixelSize: Math.round(15 * u)
    implicitHeight: Math.round(44 * u)
    implicitWidth: Math.max(Math.round(96 * u), label.implicitWidth + Math.round(32 * u))
    opacity: enabled ? 1.0 : 0.6

    contentItem: Text {
        id: label
        text: control.text
        font: control.font
        color: control.fg
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    background: Rectangle {
        radius: Math.round(10 * control.u)
        color: control.fill
        border.width: control.activeFocus ? Math.max(2, Math.round(2 * control.u)) : 1
        border.color: control.activeFocus ? control.ring : Qt.rgba(1, 1, 1, 0.12)
    }
}
