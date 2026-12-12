import QtQuick

// A vector glyph drawn from SVG body markup on a 24 x 24 grid, in one colour.
// The image is rasterised again only when the markup or the colour changes.
Item {
    id: root
    property string body: ""
    property color color: "white"
    property real size: 20
    // Hex without alpha, as SVG understands it.
    readonly property string hex: "#" + [color.r, color.g, color.b].map(function (c) {
        var h = Math.round(c * 255).toString(16)
        return h.length < 2 ? "0" + h : h
    }).join("")
    readonly property string artwork: '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="'
        + hex + '" stroke="' + hex + '" stroke-width="0">' + body + '</svg>'
    implicitWidth: size
    implicitHeight: size
    Image {
        anchors.fill: parent
        source: "data:image/svg+xml;utf8," + encodeURIComponent(root.artwork)
        sourceSize: Qt.size(Math.ceil(root.size * 3), Math.ceil(root.size * 3))
        fillMode: Image.PreserveAspectFit
        smooth: true
    }
}
