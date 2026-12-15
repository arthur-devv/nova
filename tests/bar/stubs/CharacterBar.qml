import QtQuick
Rectangle {
    property var barTheme: null
    signal openRequested()
    width: StubKnobs.characterWidth; height: 32; color: "gray"
    activeFocusOnTab: true
    MouseArea { anchors.fill: parent; onClicked: parent.openRequested() }
}
