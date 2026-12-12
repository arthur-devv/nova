import QtQuick

// Battery outline filled to the level, with a charging bolt.
Item {
    id: root
    property int percent: 0
    property bool charging: false
    property color color: "white"
    property color fillColor: color
    property real size: 20
    implicitWidth: size * 1.3
    implicitHeight: size
    readonly property real innerWidth: 13 * Math.max(0, Math.min(100, percent)) / 100
    SvgIcon {
        anchors.centerIn: parent
        size: root.size
        color: root.color
        body: '<rect x="1.5" y="6.5" width="17" height="11" rx="2.5" fill="none" stroke-width="1.5"/>'
            + '<rect x="20" y="10" width="2.2" height="4" rx="1"/>'
            + '<rect x="3.5" y="8.5" width="' + root.innerWidth + '" height="7" rx="1" fill="'
            + root.fillHex + '"/>'
            + (root.charging ? '<path d="M11.5 7.5L7.5 12.6h3l-1 3.9 4-5.2h-3Z" fill="#000000" fill-opacity="0.75" stroke="#ffffff" stroke-opacity="0.9" stroke-width="0.6"/>' : '')
    }
    readonly property string fillHex: "#" + [fillColor.r, fillColor.g, fillColor.b].map(function (c) {
        var h = Math.round(c * 255).toString(16)
        return h.length < 2 ? "0" + h : h
    }).join("")
    readonly property bool showsBolt: charging
}
