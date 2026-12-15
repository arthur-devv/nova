import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../"

Panel {
    activityPending: root.busy
    id: root
    title: "Nova wallpapers"
    subtitle: "Select a wallpaper for all displays"
    headerIcon: "appearance"
    property var collection: []
    property string current: ""
    readonly property bool busy: request.busy

    AuroraRequest {
        id: request
        script: "aurora-appearance.py"
        onCompleted: result => {
            if (result.error) return
            if (!root.collection.length) root.collection = result.items
            root.current = result.current
        }
    }
    Component.onCompleted: request.run("collection")

    ColumnLayout {
        anchors.fill: parent
        spacing: 12
        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: root.collection.length > 4 ? 3 : 2
            rowSpacing: 14
            columnSpacing: 14
            Repeater {
                model: root.collection
                Button {
                    id: tile
                    required property var modelData
                    readonly property bool active: root.current === modelData.path
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 1
                    padding: 6
                    hoverEnabled: true
                    focusPolicy: Qt.StrongFocus
                    enabled: modelData.available
                    Accessible.name: modelData.name + (active ? ", current wallpaper" : "")
                    onClicked: if (!root.busy && !active) request.run("collection", [modelData.key])
                    Keys.onReturnPressed: clicked()
                    Keys.onEnterPressed: clicked()
                    background: Rectangle {
                        radius: root.theme.radiusCard
                        Behavior on color { ColorAnimation { duration: NovaScale.motion("fast") } }
                        Behavior on border.color { ColorAnimation { duration: NovaScale.motion("fast") } }
                        color: root.theme.controlSurface(tile.down, tile.hovered, tile.active, tile.enabled)
                        border.width: tile.visualFocus || tile.active ? 2 : 1
                        border.color: tile.visualFocus ? root.theme.focusRing : tile.active ? root.theme.blue :
                                      tile.hovered ? root.theme.hoverOutline : root.theme.outline
                    }
                    contentItem: ColumnLayout {
                        spacing: 4
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredHeight: 1
                            clip: true
                            Image {
                                anchors.fill: parent
                                source: tile.enabled ? "file://" + tile.modelData.path : ""
                                sourceSize: Qt.size(800, 450)
                                asynchronous: true
                                fillMode: Image.PreserveAspectCrop
                                scale: !NovaScale.reducedMotionActive && tile.hovered && !tile.down ? 1.035 : 1
                                Behavior on scale {
                                    NumberAnimation { duration: NovaScale.motion("panel"); easing.type: Easing.OutCubic }
                                }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: 8
                            Layout.rightMargin: 8
                            Text {
                                Layout.fillWidth: true
                                text: tile.modelData.name
                                color: root.theme.text
                                font.family: UiPreferences.fontFamily
                                font.pixelSize: root.theme.typeBody
                                font.weight: Font.DemiBold
                            }
                            Text {
                                text: !tile.enabled ? "Unavailable" : tile.active ? "✓  Current" : ""
                                color: root.theme.sapphire
                                font.family: UiPreferences.fontFamily
                                font.pixelSize: root.theme.typeDetail
                            }
                        }
                    }
                }
            }
        }
        Text {
            Layout.fillWidth: true
            visible: text !== ""
            text: request.error
            wrapMode: Text.WordWrap
            color: root.theme.text
            font.family: UiPreferences.fontFamily
            font.pixelSize: root.theme.typeDetail
        }
    }
}
