import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"
import "../premium" as Premium

Premium.Panel {
    id: root
    headerIcon:"quiet"
    accentColor:theme.blue

    title: "Do Not Disturb"
    subtitle: ""
    property string activeMode: ""
    property bool quietEnabled: false
    property bool dndEnabled: false
    property string actionError: ""

    FileView {
        id: quietState
        path: Quickshell.env("HOME") + "/.cache/quickshell/quiet-mode/state"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.quietEnabled = text().trim() === "1"
        onLoadFailed: root.quietEnabled = false
    }
    FileView {
        id: dndState
        path: Quickshell.env("HOME") + "/.cache/quickshell/dnd/state"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.dndEnabled = text().trim() === "1"
        onLoadFailed: root.dndEnabled = false
    }
    Process {
        id: quietAction
        command: ["bash", Quickshell.env("HOME") + "/.config/hypr/scripts/toggle-quiet-mode.sh", root.quietEnabled ? "off" : "on"]
        onExited: (code, status) => {
            root.actionError = code === 0 ? "" : "Do Not Disturb could not be changed. Try again."
            quietState.reload(); dndState.reload();
        }
    }
    Process {
        id: dndAction
        command: ["bash", Quickshell.env("HOME") + "/.config/hypr/scripts/toggle-dnd.sh"]
        onExited: (code, status) => {
            root.actionError = code === 0 ? "" : "Notification preferences could not be changed. Try again."
            dndState.reload();
        }
    }

    ScrollView {
        anchors.fill: parent
        contentWidth: availableWidth
        clip: true
        ScrollBar.vertical: MenuScrollBar {}
        ColumnLayout {
            width: parent.width
            spacing: 16
            Text {
                Layout.fillWidth: true
                visible: root.actionError !== ""
                text: root.actionError
                wrapMode: Text.WordWrap;lineHeight:UiPreferences.lineHeight
                color: root.theme.red
                font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing; font.pixelSize: root.theme.typeDetail
                Accessible.role: Accessible.AlertMessage
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: quietContent.implicitHeight + 36
                radius:root.theme.radiusCard
                color: root.quietEnabled ? Qt.alpha(root.theme.blue, 0.12) : root.theme.surface0
                border.width: 1
                border.color: root.quietEnabled ? Qt.alpha(root.theme.blue, 0.35) : root.theme.outline
                ColumnLayout {
                    id: quietContent
                    x: 18; y: 18; width: parent.width - 36; spacing: 12
                    RowLayout {
                        Layout.fillWidth: true
                        Text { Layout.fillWidth: true; text: "Simplify the desktop"; color: root.theme.text; font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing; font.pixelSize:UiPreferences.fontSize(16); font.weight: Font.DemiBold }
                        Text { text: root.quietEnabled ? "On" : "Off"; color: root.quietEnabled ? root.theme.blue : root.theme.subtext0; font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing; font.pixelSize: root.theme.typeDetail }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "Hide extra bar items and pause notification popups. Your clock, current event, workspaces and essential controls stay visible."
                        wrapMode: Text.WordWrap;lineHeight:UiPreferences.lineHeight
                        color: root.theme.subtext0; font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing; font.pixelSize: root.theme.typeDetail
                    }
                    Premium.PanelButton {
                        Layout.fillWidth: true
                        implicitHeight: 44
                        label: quietAction.running ? "Updating…" : root.quietEnabled ? "Turn quiet mode off" : "Turn quiet mode on"
                        accented: root.quietEnabled
                        enabled: !quietAction.running && !dndAction.running
                        onClicked: { root.actionError = ""; quietAction.running = true }
                    }
                }
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: notificationsContent.implicitHeight + 36
                radius:root.theme.radiusCard; color: root.theme.surface0
                border.width: 0; border.color: root.theme.outline
                ColumnLayout {
                    id: notificationsContent
                    x: 18; y: 18; width: parent.width - 36; spacing: 12
                    Text { text: "Notification popups"; color: root.theme.text; font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing; font.pixelSize:UiPreferences.fontSize(16); font.weight: Font.DemiBold }
                    Text {
                        Layout.fillWidth: true
                        text: root.quietEnabled ? "Managed by Do Not Disturb. Turn Do Not Disturb off to change this separately." : root.dndEnabled ? "Popups are paused. Notifications remain in your history." : "New notifications can appear on your desktop."
                        wrapMode: Text.WordWrap;lineHeight:UiPreferences.lineHeight
                        color: root.theme.subtext0; font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing; font.pixelSize: root.theme.typeDetail
                    }
                    Premium.PanelButton {
                        Layout.fillWidth: true
                        implicitHeight: 44
                        label: dndAction.running ? "Updating…" : root.dndEnabled ? "Allow popups" : "Pause popups"
                        enabled: !root.quietEnabled && !quietAction.running && !dndAction.running
                        onClicked: { root.actionError = ""; dndAction.running = true }
                    }
                }
            }
            Premium.PanelButton { Layout.fillWidth: true; label: "View notification history"; onClicked: root.open("notifications") }
        }
    }
}
