import QtQuick
// Declares notifModel, liveNotifs, embedded and a generic argument property.
Rectangle {
    property var notifModel: "unset"
    property var liveNotifs: "unset"
    property bool embedded: true
    property real preferredPanelHeight: 0
    property string initialMode: "unset"
    property bool maximized: false
    color: "transparent"
    property var onGone: null
    Component.onDestruction: if (onGone) onGone()
}
