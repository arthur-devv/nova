import QtQuick
import QtQuick.Layouts
import "../"

Rectangle {
    id: card
    property string title: ""
    property string iconName: ""
    property bool compact: true
    property bool collapsible: false
    property bool expanded: false
    property string summary: "Details"
    property alias details: detailsBody.content
    property alias theme: palette
    property alias actions: headerActions.data
    default property alias content: body.data
    MenuTheme { id: palette }
    implicitHeight: layout.implicitHeight + (compact ? 24 : 32)
    radius: palette.radiusCard
    color: palette.cardHighlight
    border.width: UiPreferences.highContrast ? 1 : 0
    border.color: palette.cardOutline
    ColumnLayout {
        id: layout
        x: card.compact ? 12 : 16; y: x; width: parent.width - 2*x
        spacing: card.compact ? 12 : 16
        RowLayout {
            Layout.fillWidth: true; spacing: 10
            Rectangle {
                Layout.preferredWidth: 32; Layout.preferredHeight: 32
                radius: palette.radiusControl; color: palette.iconWell
                AuroraIcon { anchors.centerIn: parent; width: 20; height: 20; iconName: card.iconName; colored: false }
            }
            Text {
                Layout.fillWidth: true; text: card.title; textFormat: Text.PlainText
                color: palette.text; font.family: UiPreferences.fontFamily
                font.pixelSize: palette.typeBody; font.weight: Font.Medium
                font.letterSpacing: UiPreferences.letterSpacing; font.wordSpacing: UiPreferences.wordSpacing; elide: Text.ElideRight
            }
            RowLayout { id: headerActions; spacing: 8 }
            DisclosureButton {
                objectName: card.objectName + "Details"
                visible: card.collapsible
                section: card.title; label: card.summary; expanded: card.expanded
                onClicked: card.expanded = !card.expanded
            }
        }
        ColumnLayout { id: body; Layout.fillWidth: true; spacing: 8; visible: implicitHeight > 0 }
        DisclosureContent { id: detailsBody; Layout.fillWidth: true; expanded: card.collapsible && card.expanded }
    }
}
