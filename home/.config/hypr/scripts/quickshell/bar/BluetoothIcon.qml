import QtQuick

// Bluetooth rune: filled when powered, outline when off, with a connected count.
Item {
    id: root
    property bool filled: false
    property int count: 0
    property color color: "white"
    property real size: 20
    implicitWidth: glyph.width + (badge.visible ? badge.width + 2 : 0)
    implicitHeight: size
    SvgIcon {
        id: glyph
        size: root.size
        color: root.color
        body: root.filled
            ? '<path d="M7 7.5l10 9-5 4.5V3l5 4.5-10 9" fill="none" stroke-width="2.4" stroke-linejoin="round" stroke-linecap="round"/>'
            : '<path d="M7 7.5l10 9-5 4.5V3l5 4.5-10 9" fill="none" stroke-width="1.5" stroke-linejoin="round" stroke-linecap="round" stroke-opacity="0.8"/>'
    }
    Text {
        id: badge
        objectName: "bluetoothCount"
        visible: root.count > 0
        anchors.left: glyph.right
        anchors.leftMargin: 2
        anchors.verticalCenter: parent.verticalCenter
        text: root.count
        color: root.color
        font.pixelSize: Math.round(root.size * 0.6)
        font.weight: Font.DemiBold
    }
}
