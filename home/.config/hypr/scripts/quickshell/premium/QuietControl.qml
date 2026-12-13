import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"

// Do Not Disturb row: a switch, plus timer options. Shared by the Notifications
// panel and the Control Centre. `theme` is the host panel's palette, so the row adds
// no MenuTheme instance.
//
// With showTimerButton false (Control Centre) the row is a clean toggle; the timer
// stays available as a secondary interaction: right-click the row, or press the
// Menu key / Shift+F10 on the switch. An active timer shows as "Until HH:mm".
Rectangle {
    id: row
    required property var theme
    property bool showTimerButton: true
    readonly property bool timerAvailable: !AuroraControl.quietEnabled && !AuroraControl.focusEnabled
    readonly property bool timed: AuroraControl.preferences.silenceUntil > AuroraControl.now
    readonly property string timerText: timed ? "Until " + Qt.formatTime(new Date(AuroraControl.preferences.silenceUntil), "HH:mm") : ""

    implicitHeight: timed ? 60 : 52
    radius: theme.radiusCard
    color: theme.controlSurface(false, hover.hovered, quietSwitch.checked, false)
    border.width: 1
    border.color: quietSwitch.checked ? Qt.alpha(theme.blue, 0.32) : theme.cardOutline
    Behavior on color { ColorAnimation { duration: UiPreferences.reducedMotion ? 0 : row.theme.motionFast } }

    function openTimerMenu(item, x, y) {
        if (!timerAvailable) return;
        durationMenu.popup(item, x, y);
    }

    HoverHandler { id: hover }
    // Secondary interaction for the timer. A MouseArea (not a TapHandler) accepts the
    // press, so the host panel's own right-click menu does not open as well.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        onClicked: mouse => row.openTimerMenu(row, mouse.x, mouse.y)
    }
    AuroraToolTip {
        visible: !row.showTimerButton && row.timerAvailable && hover.hovered && !durationMenu.visible
        text: "Right-click for timer options"
    }
    Process {id:quietAction;onExited:(code,status)=>{AuroraControl.quietReader.reload();AuroraControl.dndReader.reload();if(code!==0)AuroraFeedback.show("Do Not Disturb could not be changed.");}}
    AuroraMenu {
        id: durationMenu
        AuroraMenuItem { text: "30 minutes"; onTriggered: AuroraControl.silence("30") }
        AuroraMenuItem { text: "1 hour"; onTriggered: AuroraControl.silence("60") }
        AuroraMenuItem { text: "Until tomorrow at 08:00"; onTriggered: AuroraControl.silence("tomorrow") }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 17
        anchors.rightMargin: 12
        spacing: 6
        AuroraIcon { Layout.preferredWidth: 22; Layout.preferredHeight: 22; iconName: "sleep"; colored: false }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: row.showTimerButton ? 0 : 4
            spacing: 0
            Text {
                Layout.fillWidth: true
                text: "Do Not Disturb"
                elide: Text.ElideRight
                color: row.theme.text
                font.family: UiPreferences.fontFamily
                font.pixelSize: UiPreferences.fontSize(13)
                font.weight: Font.DemiBold
            }
            Text {
                visible: !row.showTimerButton && row.timed
                Layout.fillWidth: true
                text: row.timerText
                elide: Text.ElideRight
                color: row.theme.blue
                font.family: UiPreferences.fontFamily
                font.pixelSize: row.theme.typeDetail
            }
        }
        PanelButton {
            id: duration
            visible: row.showTimerButton
            implicitHeight: 30
            leftPadding: 8
            rightPadding: 8
            enabled: row.timerAvailable
            label: (row.timed ? row.timerText : "Timer") + " ▾"
            onClicked: durationMenu.popup(duration, 0, duration.height + 4)
        }
        Switch {
            id:quietSwitch;objectName:"referenceQuiet";checked:AuroraControl.quietEnabled || AuroraControl.dndEnabled;enabled:!quietAction.running
            Accessible.name:"Do Not Disturb"
            Accessible.description:row.timed?row.timerText:(row.timerAvailable?"Menu key for timer options":"")
            implicitWidth:40;implicitHeight:30;padding:0
            Keys.onMenuPressed:row.openTimerMenu(quietSwitch,0,quietSwitch.height+4)
            Keys.onPressed:event=>{if(event.key===Qt.Key_F10&&(event.modifiers&Qt.ShiftModifier)){row.openTimerMenu(quietSwitch,0,quietSwitch.height+4);event.accepted=true;}}
            onToggled: {
                if (AuroraControl.quietEnabled) {
                    quietAction.command = ["bash", Quickshell.env("HOME") + "/.config/hypr/scripts/toggle-quiet-mode.sh", "off"]
                    quietAction.running = true
                } else AuroraControl.silence(checked ? "on" : "off")
            }
            indicator:Rectangle {x:2;y:5;width:36;height:20;radius:10;color:quietSwitch.checked?row.theme.blue:row.theme.surface2;border.width:quietSwitch.visualFocus?2:0;border.color:row.theme.focusRing
                Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion?0:row.theme.motionFast}}
                Rectangle {x:quietSwitch.checked?18:2;y:2;width:16;height:16;radius:8;color:quietSwitch.checked?row.theme.onAccent:row.theme.text
                    Behavior on x {NumberAnimation {duration:UiPreferences.reducedMotion?0:row.theme.motionFast;easing.type:Easing.OutCubic}}}}
        }
    }
}
