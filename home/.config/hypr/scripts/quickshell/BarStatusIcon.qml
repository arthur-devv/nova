import QtQuick

// Compact, filled status symbols. SVG is rasterised only when state/colour changes.
Item {
    id: root
    property string kind: "sound"
    property real volume: 0
    property bool muted: false
    property bool paused: false
    property bool unread: false
    property color foreground: "white"
    property color accent: foreground
    property color surface: "transparent"
    readonly property int level: muted || volume <= 0 ? 0 : volume <= 33 ? 1 : volume <= 66 ? 2 : 3
    readonly property string speaker: "M3.5 8.5h3L11 4.8c.65-.53 1.6-.08 1.6.76v12.88c0 .84-.95 1.29-1.6.76l-4.5-3.7h-3a1 1 0 0 1-1-1v-5a1 1 0 0 1 1-1Z"
    readonly property string bell: "M12 3.25C8.55 3.25 6.25 5.75 6.25 9v3.35c0 1.1-.45 2.05-1.3 3l-.55.6c-.6.66-.13 1.7.76 1.7h13.68c.89 0 1.36-1.04.76-1.7l-.55-.6c-.85-.95-1.3-1.9-1.3-3V9c0-3.25-2.3-5.75-5.75-5.75Z M9.6 19.4a2.4 2.4 0 0 0 4.8 0Z"
    readonly property string waves: muted ? "M16 9.5l5 5 M21 9.5l-5 5"
        : level === 1 ? "M15.5 10.25a2.75 2.75 0 0 1 0 3.5"
        : level === 2 ? "M15.5 8.5a5 5 0 0 1 0 7"
        : level === 3 ? "M15.5 8.5a5 5 0 0 1 0 7 M18.5 5.5a9.2 9.2 0 0 1 0 13" : ""
    readonly property string artwork: '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
        + '<path fill="' + foreground + '" d="' + (kind === "sound" ? speaker : bell) + '"/>'
        + (kind === "sound" && waves ? '<path fill="none" stroke="' + foreground + '" stroke-width="1.65" stroke-linecap="round" d="' + waves + '"/>' : '')
        + (kind === "notifications" && unread ? '<circle cx="20" cy="4" r="2.4" fill="' + surface + '"/><circle cx="20" cy="4" r="1.6" fill="' + accent + '"/>' : '')
        + '</svg>'
    width: 20
    height: 20
    Image {
        anchors.fill: parent
        source: "data:image/svg+xml;utf8," + encodeURIComponent(root.artwork)
        sourceSize: Qt.size(Math.ceil(width * 3), Math.ceil(height * 3))
        fillMode: Image.PreserveAspectFit
        smooth: true
    }
}
