import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../"

Panel {
    id: root
    title: "Clock"
    headerIcon: "clock"
    accentColor: theme.blue
    property var clockState: ClockService
    property double now: Date.now()
    subtitle: Qt.formatDateTime(new Date(now), "ddd, d MMM")
    readonly property bool ready: !!clockState
    readonly property string timerStatus: !ready ? "Timer unavailable" : clockState.running ? "Running" : clockState.secondsLeft === 0 ? "Finished" : clockState.remaining < clockState.duration ? "Paused" : "Ready"
    function countdown() {
        let sec = ready ? clockState.secondsLeft : 300;
        let h = Math.floor(sec / 3600), m = Math.floor(sec % 3600 / 60), s = sec % 60;
        return (h ? h + ":" : "") + String(m).padStart(2, "0") + ":" + String(s).padStart(2, "0");
    }
    Timer {
        interval: 1000
        running: root.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = Date.now()
    }
    headerActions: [
        Text {
            text: Qt.formatDateTime(new Date(root.now), "HH:mm")
            Accessible.name: "Local time " + text
            font.family: UiPreferences.fontFamily
            font.pixelSize: root.theme.typeTitle
            font.features: {
                "tnum": 1
            }
            font.weight: Font.Medium
            color: root.theme.text
        }
    ]
    Flickable {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: card.height
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        ScrollBar.vertical: MenuScrollBar {}
        MenuCard {
            id: card
            width: scroll.width
            implicitHeight: timerLayout.implicitHeight + 2 * padding
            height: Math.max(scroll.height, implicitHeight)
            ColumnLayout {
                id: timerLayout
                anchors.fill: parent
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    SectionLabel {
                        text: "Timer"
                    }
                    Item {
                        Layout.fillWidth: true
                    }
                    Text {
                        text: root.timerStatus
                        color: root.accentColor
                        font.family: UiPreferences.fontFamily
                        font.pixelSize: root.theme.typeBody
                        font.weight: Font.Medium
                    }
                }
                Text {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    verticalAlignment: Text.AlignVCenter
                    text: root.countdown()
                    horizontalAlignment: Text.AlignHCenter
                    color: root.theme.text
                    font.family: UiPreferences.fontFamily
                    font.pixelSize: 44
                    font.weight: Font.Medium
                    font.features: {
                        "tnum": 1
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: [5, 15, 25]
                        PanelButton {
                            required property int modelData
                            objectName: "timer-preset-" + modelData
                            Layout.fillWidth: true
                            label: modelData + " min"
                            leftPadding: 4
                            rightPadding: 4
                            selected: root.ready && root.clockState.duration === modelData * 60000
                            accentColor: root.accentColor
                            enabled: root.ready && !root.clockState.running
                            onClicked: root.clockState.preset(modelData)
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "Minutes"
                        color: root.theme.subtext0
                        font.family: UiPreferences.fontFamily
                        font.pixelSize: root.theme.typeBody
                    }
                    PanelButton {
                        label: "−"
                        implicitWidth: 48
                        Accessible.name: "Decrease timer by one minute"
                        enabled: root.ready && !root.clockState.running && root.clockState.duration > 60000
                        onClicked: root.clockState.preset(Math.round(root.clockState.duration / 60000) - 1)
                    }
                    AuroraTextField {
                        id: minutes
                        Layout.fillWidth: true
                        text: root.ready ? String(Math.round(root.clockState.duration / 60000)) : "5"
                        enabled: root.ready && !root.clockState.running
                        horizontalAlignment: TextInput.AlignHCenter
                        validator: IntValidator {
                            bottom: 1
                            top: 180
                        }
                        Accessible.name: "Timer duration in minutes, from 1 to 180"
                        onEditingFinished: if (root.ready) {
                            if (acceptableInput)
                                root.clockState.preset(Number(text));
                            else
                                text = String(Math.round(root.clockState.duration / 60000));
                        }
                    }
                    PanelButton {
                        label: "+"
                        implicitWidth: 48
                        Accessible.name: "Increase timer by one minute"
                        enabled: root.ready && !root.clockState.running && root.clockState.duration < 10800000
                        onClicked: root.clockState.preset(Math.round(root.clockState.duration / 60000) + 1)
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    PanelButton {
                        objectName: "timer-reset"
                        label: "Reset"
                        Layout.fillWidth: true
                        enabled: root.ready
                        onClicked: root.clockState.reset()
                    }
                    PanelButton {
                        objectName: "timer-start"
                        label: root.ready && root.clockState.running ? "Pause" : root.ready && root.clockState.secondsLeft === 0 ? "Start again" : "Start timer"
                        accented: true
                        accentColor: root.accentColor
                        Layout.fillWidth: true
                        enabled: root.ready
                        onClicked: root.clockState.toggle()
                    }
                }
            }
        }
    }
}
