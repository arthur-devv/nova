import QtQuick
import QtQuick.Layouts
import "../"
import "../premium"
import "BatteryLogic.js" as Logic

// Battery and power panel (CR-018). Reads only status.power and status.profile.
Panel {
    id: root

    title: "Power"
    subtitle: ""

    // Tests pass a stub object here.
    property var status: NovaStatus
    property int switchTimeoutMs: 5000

    readonly property var power: status ? status.power : null
    readonly property var profile: status ? status.profile : null
    readonly property var info: Logic.summary(power)
    readonly property string emptyMessage: Logic.emptyText(power)
    readonly property var rows: Logic.batteryRows(power)
    readonly property var choices: Logic.profileChoices(profile)
    readonly property bool powerKnown: power !== null && power !== undefined && typeof power === "object"
    readonly property string activeProfile: profile && typeof profile.active === "string" ? profile.active : ""

    property string pendingProfile: ""
    property bool switchFailed: false

    readonly property color levelColor: info.band === "error" ? NovaColors.danger
        : info.band === "warning" ? NovaColors.warning : NovaColors.accent

    function choose(name) {
        if (pendingProfile !== "" || name === activeProfile)
            return
        switchFailed = false
        pendingProfile = name
        status.setProfile(name)
        if (pendingProfile !== "")
            switchTimer.restart()
    }

    onActiveProfileChanged: {
        if (pendingProfile !== "" && activeProfile === pendingProfile) {
            pendingProfile = ""
            switchTimer.stop()
        }
    }

    Timer {
        id: switchTimer
        interval: root.switchTimeoutMs
        onTriggered: {
            if (root.pendingProfile !== "") {
                root.pendingProfile = ""
                root.switchFailed = true
            }
        }
    }

    component Label: Text {
        color: NovaColors.textPrimary
        font.pixelSize: NovaScale.px(14)
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
    }

    component Card: Rectangle {
        default property alias cardContent: inner.data
        Layout.fillWidth: true
        implicitHeight: inner.implicitHeight + NovaScale.px(24)
        radius: NovaScale.px(12)
        color: NovaColors.surfaceRaised
        border.width: 1
        border.color: NovaColors.border
        ColumnLayout {
            id: inner
            x: NovaScale.px(12)
            y: NovaScale.px(12)
            width: parent.width - NovaScale.px(24)
            spacing: NovaScale.px(8)
        }
    }

    Flickable {
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: column
            width: parent.width
            spacing: NovaScale.px(12)

            Card {
                visible: root.powerKnown && root.emptyMessage !== ""
                Label {
                    objectName: "emptyText"
                    Layout.fillWidth: true
                    text: root.emptyMessage
                }
            }

            Card {
                objectName: "summaryCard"
                visible: root.info.hasBattery && root.emptyMessage === ""
                Label {
                    objectName: "percentText"
                    text: root.info.percent + "%"
                    font.pixelSize: NovaScale.px(40)
                    font.weight: Font.DemiBold
                    Accessible.name: "Battery level " + root.info.percent + " percent"
                }
                Rectangle {
                    objectName: "levelBar"
                    Layout.fillWidth: true
                    Layout.preferredHeight: NovaScale.px(10)
                    radius: height / 2
                    color: NovaColors.surfaceSunken
                    property color fillColor: root.levelColor
                    property int level: root.info.percent
                    Rectangle {
                        width: parent.width * parent.level / 100
                        height: parent.height
                        radius: parent.radius
                        color: parent.fillColor
                    }
                }
                Label {
                    objectName: "statusText"
                    Layout.fillWidth: true
                    text: root.info.statusText
                    color: NovaColors.textSecondary
                }
            }

            Card {
                objectName: "batteryList"
                visible: root.rows.length >= 2 && root.emptyMessage === ""
                Repeater {
                    model: root.rows
                    delegate: RowLayout {
                        required property var modelData
                        objectName: "batteryRow"
                        Layout.fillWidth: true
                        Label {
                            objectName: "rowLabel"
                            Layout.fillWidth: true
                            text: modelData.label
                        }
                        Label {
                            objectName: "rowPercent"
                            text: modelData.percent + "%"
                        }
                        Label {
                            objectName: "rowState"
                            text: modelData.stateText
                            color: NovaColors.textSecondary
                        }
                    }
                }
            }

            Card {
                visible: root.powerKnown
                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        Layout.fillWidth: true
                        text: "Power source"
                    }
                    Label {
                        objectName: "sourceValue"
                        text: Logic.sourceText(root.power)
                        color: NovaColors.textSecondary
                    }
                }
            }

            Card {
                objectName: "profileSection"
                visible: root.powerKnown
                Label {
                    text: "Power profile"
                    font.weight: Font.DemiBold
                }
                RowLayout {
                    Layout.fillWidth: true
                    visible: root.choices.length > 0
                    spacing: NovaScale.px(8)
                    Repeater {
                        model: root.choices
                        delegate: Rectangle {
                            id: choiceButton
                            required property var modelData
                            objectName: "profile-" + modelData.name
                            Layout.fillWidth: true
                            Layout.preferredHeight: NovaScale.px(40)
                            radius: NovaScale.px(8)
                            color: modelData.active ? NovaColors.accent : NovaColors.surface
                            border.width: choiceButton.activeFocus ? 2 : 1
                            border.color: choiceButton.activeFocus ? NovaColors.focusRing : NovaColors.border
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: modelData.label + (modelData.active ? ", selected" : "")
                            Accessible.onPressAction: root.choose(modelData.name)
                            Keys.onReturnPressed: root.choose(modelData.name)
                            Keys.onSpacePressed: root.choose(modelData.name)
                            Text {
                                anchors.centerIn: parent
                                text: choiceButton.modelData.label
                                textFormat: Text.PlainText
                                color: choiceButton.modelData.active ? NovaColors.textOnAccent : NovaColors.textPrimary
                                font.pixelSize: NovaScale.px(13)
                                font.weight: choiceButton.modelData.active ? Font.DemiBold : Font.Normal
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.choose(choiceButton.modelData.name)
                            }
                        }
                    }
                }
                Label {
                    objectName: "profileHint"
                    Layout.fillWidth: true
                    color: root.switchFailed ? NovaColors.danger : NovaColors.textSecondary
                    text: root.choices.length === 0 ? "Power profiles are not available on this system"
                        : root.pendingProfile !== "" ? "Switching…"
                        : root.switchFailed ? "Could not change the power profile"
                        : "Choose how Nova balances speed and battery life"
                }
            }
        }
    }
}
