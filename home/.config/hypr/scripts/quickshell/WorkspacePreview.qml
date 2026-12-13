import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// A pointer-transparent preview. Release all captures as soon as the pointer leaves.
PanelWindow {
    id: preview
    required property Item button
    readonly property string workspace: button ? button.wsId : ""
    property bool ready: false
    readonly property var windows: ready && workspace ? WindowIndex.inWorkspace(workspace) : []
    readonly property int count: windows.length
    readonly property int columns: count > 1 ? 2 : 1
    readonly property int tileWidth: NovaScale.px(columns === 1 ? 286 : 216)
    readonly property int gap: NovaScale.px(10)
    readonly property int padding: NovaScale.px(13)

    onWorkspaceChanged: {
        ready = false
        delay.stop()
        if (workspace) delay.start()
    }
    Timer {
        id: delay
        interval: 320
        onTriggered: {
            WindowIndex.refresh()
            preview.ready = true
        }
    }

    visible: ready && count > 0
    property real reveal: 1
    onVisibleChanged: {
        enter.stop()
        reveal = 1
        if (visible && enter.duration) {
            reveal = 0
            enter.start()
        }
    }
    NumberAnimation {
        id: enter
        target: preview
        property: "reveal"
        to: 1
        duration: NovaScale.motion("fast")
        easing.type: Easing.OutCubic
    }
    color: "transparent"
    anchors { left: true; bottom: true }
    margins.bottom: gap
    margins.left: {
        if (!button || !screen) return gap
        const center = button.mapToItem(null, button.width / 2, 0).x
        return Math.round(Math.max(gap, Math.min(screen.width - implicitWidth - gap, center - implicitWidth / 2)))
    }
    implicitWidth: 2 * padding + columns * tileWidth + (columns - 1) * gap
    implicitHeight: layout.implicitHeight + 2 * padding
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nova-workspace-preview"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    Rectangle {
        anchors.fill: parent
        transformOrigin: Item.Bottom
        scale: 0.975 + 0.025 * preview.reveal
        opacity: preview.reveal
        transform: Translate { y: NovaScale.px(8) * (1 - preview.reveal) }
        radius: NovaScale.px(17)
        color: NovaColors.surface
        border.color: Qt.alpha(NovaColors.textPrimary, 0.19)

        Column {
            id: layout
            x: preview.padding
            y: preview.padding
            spacing: preview.gap
            RowLayout {
                width: preview.implicitWidth - 2 * preview.padding
                spacing: preview.gap
                Text {
                    Layout.fillWidth: true
                    readonly property string nickname: AuroraControl.workspaceName(preview.workspace)
                    text: "Workspace " + preview.workspace + (nickname ? " · " + nickname : "")
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.family: UiPreferences.fontFamily
                    font.pixelSize: NovaScale.font(14)
                    font.weight: Font.DemiBold
                    color: NovaColors.textPrimary
                }
                Text {
                    text: preview.count === 1 ? "1 window" : preview.count + " windows"
                    color: NovaColors.textSecondary
                    font.family: UiPreferences.fontFamily
                    font.pixelSize: NovaScale.font(12)
                }
            }
            Grid {
                columns: preview.columns
                spacing: preview.gap
                Repeater {
                    model: preview.windows.slice(0, 4)
                    delegate: Column {
                        id: tile
                        required property var modelData
                        readonly property var app: DesktopEntries.heuristicLookup(modelData.app)
                        readonly property string icon: app && app.icon ? Quickshell.iconPath(app.icon, true) : ""
                        width: preview.tileWidth
                        spacing: NovaScale.px(7)
                        Rectangle {
                            width: tile.width
                            height: Math.round(width * 9 / 16)
                            radius: NovaScale.radius("control")
                            color: NovaColors.surfaceSunken
                            ScreencopyView {
                                id: shot
                                anchors.centerIn: parent
                                width: Math.min(parent.width, parent.height * ratio)
                                height: width / ratio
                                readonly property real ratio: sourceSize.height > 0 && sourceSize.width > 0
                                                              ? sourceSize.width / sourceSize.height : 16 / 9
                                constraintSize: Qt.size(parent.width, parent.height)
                                captureSource: preview.visible ? tile.modelData.captureSource || null : null
                                paintCursor: false
                                live: preview.visible
                            }
                            Image {
                                anchors.centerIn: parent
                                visible: !shot.hasContent
                                source: tile.icon || Qt.resolvedUrl("AuroraMark.svg")
                                width: NovaScale.px(48)
                                height: width
                                sourceSize: Qt.size(96, 96)
                                fillMode: Image.PreserveAspectFit
                            }
                        }
                        RowLayout {
                            width: tile.width
                            spacing: NovaScale.px(7)
                            Image {
                                visible: source.toString() !== ""
                                source: tile.icon
                                Layout.preferredWidth: NovaScale.px(18)
                                Layout.preferredHeight: Layout.preferredWidth
                                sourceSize: Qt.size(36, 36)
                            }
                            Text {
                                Layout.fillWidth: true
                                text: tile.modelData.title || tile.modelData.app
                                textFormat: Text.PlainText
                                maximumLineCount: 1
                                elide: Text.ElideRight
                                color: NovaColors.textPrimary
                                font.family: UiPreferences.fontFamily
                                font.pixelSize: NovaScale.font(13)
                            }
                        }
                    }
                }
            }
            Text {
                visible: preview.count > 4
                text: "+" + (preview.count - 4) + " more"
                color: NovaColors.textSecondary
                font.pixelSize: NovaScale.font(12)
                font.family: UiPreferences.fontFamily
            }
        }
    }
}
