import QtQuick
import QtQuick.Layouts
import "../"

// One connected device: a game controller (ControllerService.model row) or a
// Bluetooth audio device (BluetoothAudio.model row). `theme` is the host panel's
// palette, so the card adds no MenuTheme instance. Battery is shown only when a
// source reports it; `showUnknownBattery` decides whether "unavailable" is said.
Rectangle {
    id: card
    required property var theme
    property string name: ""
    property string transport: ""
    property int percent: -1
    property bool charging: false
    property bool full: false
    property string iconName: "controller"
    property string statusText: ""
    property bool showUnknownBattery: true
    property bool clickable: false
    signal activated()

    readonly property bool batteryKnown: percent >= 0
    readonly property bool critical: batteryKnown && !charging && percent <= ControllerService.criticalThreshold
    readonly property bool low: batteryKnown && !charging && percent <= ControllerService.lowThreshold
    readonly property color levelColor: critical ? theme.red : low ? theme.peach : charging ? theme.blue : theme.text
    readonly property string connectionText: statusText !== "" ? statusText : transport === "bluetooth" ? "Bluetooth · Connected"
        : transport === "usb" ? "USB · Connected" : "Connected"
    readonly property string chargeText: charging ? "Charging" : full ? "Fully charged" : ""

    // Same glyph ladder as watchers/battery_fetch.sh, so both battery displays agree.
    function batteryGlyph() {
        const p = percent;
        if (charging || full)
            return p >= 90 ? "󰂅" : p >= 80 ? "󰂋" : p >= 60 ? "󰂊" : p >= 40 ? "󰢞" : p >= 20 ? "󰂆" : "󰢜";
        return p >= 90 ? "󰁹" : p >= 80 ? "󰂂" : p >= 70 ? "󰂁" : p >= 60 ? "󰂀" : p >= 50 ? "󰁿"
            : p >= 40 ? "󰁾" : p >= 30 ? "󰁽" : p >= 20 ? "󰁼" : p >= 10 ? "󰁻" : "󰁺";
    }

    implicitHeight: Math.max(64, content.implicitHeight + 2 * theme.spaceSmall + 4)
    radius: theme.radiusCard
    readonly property bool hovered: hover.hovered
    color: clickable && tap.pressed ? theme.surface1 : hovered ? theme.surface0 : Qt.alpha(theme.surface0, 0.65)
    border.width: 1
    border.color: low ? Qt.alpha(levelColor, 0.35) : hovered ? theme.hoverOutline : theme.outline
    Behavior on color { ColorAnimation { duration: UiPreferences.reducedMotion ? 0 : card.theme.motionFast } }
    Behavior on border.color { ColorAnimation { duration: UiPreferences.reducedMotion ? 0 : card.theme.motionFast } }
    HoverHandler { id: hover; cursorShape: card.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler { id: tap; enabled: card.clickable; onTapped: card.activated() }

    Accessible.role: clickable ? Accessible.Button : Accessible.StaticText
    Accessible.name: name + ", " + connectionText
        + (batteryKnown ? ", battery " + percent + " percent" : showUnknownBattery ? ", battery level unavailable" : "")
        + (chargeText ? ", " + chargeText : "") + (critical ? ", battery critically low" : low ? ", battery low" : "")

    RowLayout {
        id: content
        anchors.fill: parent
        anchors.leftMargin: card.theme.spaceSmall + 4
        anchors.rightMargin: card.theme.spaceSmall + 6
        spacing: card.theme.spaceSmall + 4

        Rectangle {
            Layout.preferredWidth: 36; Layout.preferredHeight: 36
            radius: card.theme.radiusControl
            color: Qt.alpha(card.theme.blue, 0.12)
            AuroraIcon { anchors.centerIn: parent; width: 20; height: 20; iconName: card.iconName; colored: UiPreferences.colorfulControls }
        }
        ColumnLayout {
            Layout.fillWidth: true; spacing: 2
            Text {
                Layout.fillWidth: true
                text: card.name; textFormat: Text.PlainText; elide: Text.ElideRight
                color: card.theme.text
                font.family: UiPreferences.fontFamily; font.pixelSize: card.theme.typeBody; font.weight: Font.Medium
            }
            Text {
                Layout.fillWidth: true
                text: card.connectionText; textFormat: Text.PlainText; elide: Text.ElideRight
                color: card.transport === "bluetooth" ? card.theme.blue : card.theme.subtext0
                font.family: UiPreferences.fontFamily; font.pixelSize: card.theme.typeDetail
            }
        }
        ColumnLayout {
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter; spacing: 2
            RowLayout {
                visible: card.batteryKnown
                Layout.alignment: Qt.AlignRight; spacing: 6
                Text {
                    text: card.batteryGlyph(); color: card.levelColor
                    font.family: "Iosevka Nerd Font"; font.pixelSize: UiPreferences.fontSize(18)
                    Behavior on color { ColorAnimation { duration: UiPreferences.reducedMotion ? 0 : card.theme.motionFast } }
                }
                Text {
                    text: card.percent + "%"; color: card.levelColor
                    font.family: UiPreferences.fontFamily; font.pixelSize: card.theme.typeBody; font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
            Text {
                visible: !card.batteryKnown && card.showUnknownBattery
                Layout.alignment: Qt.AlignRight
                text: "Battery unavailable"; color: card.theme.subtext1
                font.family: UiPreferences.fontFamily; font.pixelSize: card.theme.typeDetail
            }
            Text {
                visible: card.chargeText !== ""
                Layout.alignment: Qt.AlignRight
                text: card.chargeText; color: card.charging ? card.theme.blue : card.theme.green
                font.family: UiPreferences.fontFamily; font.pixelSize: card.theme.typeDetail
            }
        }
    }
}
