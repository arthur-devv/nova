// AT-12 (manual review): renders every colour role with its name, value and
// contrast ratio against background and surface, plus the scale values.
//
// To look at it, run Quickshell on a folder that holds this file as shell.qml
// next to NovaColors.qml, NovaScale.qml, NovaThemeLogic.js and aurora-theme.json:
//   quickshell -p <folder>/shell.qml
// Toggle high contrast with the button; the view follows palette and settings
// changes live.
import QtQuick
import QtQuick.Layouts
import Quickshell

ShellRoot {
    id: root

    readonly property var textRoles: ["textPrimary", "textSecondary", "textMuted", "border", "focusRing"]

    FloatingWindow {
        id: window
        title: "Nova colour roles"
        implicitWidth: NovaScale.px(760)
        implicitHeight: NovaScale.px(720)
        color: NovaColors.background

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: NovaScale.space("medium")
            spacing: NovaScale.space("small")

            RowLayout {
                spacing: NovaScale.space("medium")
                Text {
                    text: "Nova colour roles"
                    color: NovaColors.textPrimary
                    font.pixelSize: NovaScale.type("title")
                }
                Item { Layout.fillWidth: true }
                Rectangle {
                    implicitWidth: toggleLabel.implicitWidth + NovaScale.px(24)
                    implicitHeight: NovaScale.px(36)
                    radius: NovaScale.radius("control")
                    color: NovaColors.accent
                    border.width: toggleArea.activeFocus ? NovaScale.px(2) : 0
                    border.color: NovaColors.focusRing
                    Text {
                        id: toggleLabel
                        anchors.centerIn: parent
                        text: NovaColors.highContrastActive ? "High contrast: on" : "High contrast: off"
                        color: NovaColors.textOnAccent
                        font.pixelSize: NovaScale.type("body")
                    }
                    MouseArea {
                        id: toggleArea
                        anchors.fill: parent
                        onClicked: NovaColors.highContrast = !NovaColors.highContrast
                    }
                }
            }

            Text {
                text: "factor " + NovaScale.factor + "   text scale " + NovaScale.textScaleActive
                      + "   adjusted: " + (NovaColors.adjusted.length ? NovaColors.adjusted.join(", ") : "none")
                color: NovaColors.textSecondary
                font.pixelSize: NovaScale.type("detail")
            }

            Repeater {
                model: NovaColors.roleNames
                delegate: Rectangle {
                    required property string modelData
                    readonly property string value: NovaColors.role(modelData)
                    Layout.fillWidth: true
                    implicitHeight: NovaScale.px(34)
                    radius: NovaScale.radius("control")
                    color: NovaColors.surface
                    border.width: NovaScale.px(1)
                    border.color: NovaColors.border

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: NovaScale.space("small")
                        anchors.rightMargin: NovaScale.space("small")
                        spacing: NovaScale.space("small")
                        Rectangle {
                            implicitWidth: NovaScale.px(56)
                            implicitHeight: NovaScale.px(22)
                            radius: NovaScale.px(4)
                            color: value
                            border.width: NovaScale.px(1)
                            border.color: NovaColors.border
                        }
                        Text {
                            Layout.preferredWidth: NovaScale.px(140)
                            text: modelData
                            color: NovaColors.textPrimary
                            font.pixelSize: NovaScale.type("body")
                        }
                        Text {
                            Layout.preferredWidth: NovaScale.px(100)
                            text: value
                            color: NovaColors.textSecondary
                            font.pixelSize: NovaScale.type("detail")
                        }
                        Text {
                            Layout.fillWidth: true
                            // scrim has an alpha channel: its ratio is not meaningful
                            text: modelData === "scrim" ? "overlay"
                                  : "bg " + NovaColors.contrastRatio(value.slice(-7), NovaColors.background).toFixed(2)
                                    + "   surface " + NovaColors.contrastRatio(value.slice(-7), NovaColors.surface).toFixed(2)
                            color: NovaColors.textMuted
                            font.pixelSize: NovaScale.type("detail")
                        }
                        // sample of text drawn in this role on the surface
                        Text {
                            text: "Aa"
                            color: value
                            font.pixelSize: NovaScale.type("section")
                        }
                    }
                }
            }
        }
        Component.onCompleted: console.log("SWATCHES " + NovaColors.roleNames.length)
    }
}
