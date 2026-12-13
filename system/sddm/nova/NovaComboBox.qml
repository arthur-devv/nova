import QtQuick
import QtQuick.Controls

ComboBox {
    id: control
    property real u: 1
    property color fill: "#2c3039"
    property color hoverFill: "#353a45"
    property color fg: "#eef0f6"
    property color ring: "#9db2e0"
    property string fontName: "Inter"

    font.family: fontName
    font.pixelSize: Math.round(15 * u)
    implicitHeight: Math.round(44 * u)
    opacity: enabled ? 1.0 : 0.6

    contentItem: Text {
        leftPadding: Math.round(20 * control.u)
        rightPadding: Math.round(36 * control.u)
        text: control.displayText
        font: control.font
        color: control.fg
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    indicator: Text {
        x: control.width - width - Math.round(18 * control.u)
        y: (control.height - height) / 2
        text: "▾"
        font: control.font
        color: control.fg
    }
    background: Rectangle {
        radius: height / 2
        color: control.fill
        border.width: control.activeFocus ? Math.max(2, Math.round(2 * control.u)) : 1
        border.color: control.activeFocus ? control.ring : Qt.rgba(1, 1, 1, 0.12)
    }
    delegate: ItemDelegate {
        width: control.width
        height: Math.round(40 * control.u)
        highlighted: control.highlightedIndex === index
        contentItem: Text {
            text: modelData
            font: control.font
            color: control.fg
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        background: Rectangle {
            color: parent.highlighted ? control.hoverFill : "transparent"
        }
    }
    popup: Popup {
        y: control.height + 4
        width: control.width
        padding: 1
        implicitHeight: Math.min(contentItem.implicitHeight + 2, Math.round(300 * control.u))
        contentItem: ListView {
            clip: true
            implicitHeight: contentHeight
            model: control.popup.visible ? control.delegateModel : null
            currentIndex: control.highlightedIndex
        }
        background: Rectangle {
            radius: Math.round(14 * control.u)
            color: Qt.rgba(control.fill.r, control.fill.g, control.fill.b, 1)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.12)
        }
    }
}
