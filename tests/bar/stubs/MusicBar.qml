import QtQuick
Rectangle {
    property var barTheme: null
    property real availableWidth: 300
    property bool selected: false
    signal openRequested()
    width: Math.min(availableWidth, StubKnobs.musicWidth); height: 40; color: "gray"
    objectName: "musicBar"
    MouseArea { anchors.fill: parent; onClicked: parent.openRequested() }
}
