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
    readonly property int inset: compact ? palette.spaceRow : palette.spaceMedium
    implicitHeight: layout.implicitHeight + 2 * inset
    radius: palette.radiusCard
    color: palette.cardHighlight
    border.width: UiPreferences.highContrast ? 1 : 0
    border.color: palette.cardOutline
    ColumnLayout {
        id: layout
        x: card.inset; y: x; width: parent.width - 2*x
        spacing: card.inset
        RowLayout {
            Layout.fillWidth: true; spacing: palette.spaceRow
            Rectangle {
                Layout.preferredWidth: 32; Layout.preferredHeight: 32
                radius: palette.radiusControl; color: palette.iconWell
                AuroraIcon { anchors.centerIn: parent; width: 20; height: 20; iconName: card.iconName; colored: false }
            }
            Text {
                Layout.fillWidth: true; text: card.title; textFormat: Text.PlainText
                color: palette.text; font.family: UiPreferences.fontFamily
                font.pixelSize: palette.typeBody; font.weight: Font.DemiBold
                font.letterSpacing: UiPreferences.letterSpacing; font.wordSpacing: UiPreferences.wordSpacing; elide: Text.ElideRight
            }
            RowLayout { id: headerActions; spacing: palette.spaceSmall }
            DisclosureButton {
                objectName: card.objectName + "Details"
                visible: card.collapsible
                section: card.title; label: card.summary; expanded: card.expanded
                onClicked: card.expanded = !card.expanded
            }
        }
        ColumnLayout { id: body; Layout.fillWidth: true; spacing: palette.spaceSmall; visible: implicitHeight > 0 }
        DisclosureContent { id: detailsBody; Layout.fillWidth: true; expanded: card.collapsible && card.expanded }
    }
}
