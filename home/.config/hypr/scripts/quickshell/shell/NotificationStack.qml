import QtQuick
import "../"

// The column of cards; the content of the popup window.
Item {
    id: stack
    required property var popups

    readonly property alias column: cards
    width: popups.cardWidth
    height: cards.height

    Column {
        id: cards
        spacing: NovaScale.space("small")
        Repeater {
            model: stack.popups.cardModel
            delegate: NotificationCard {
                popups: stack.popups
            }
        }
    }

    HoverHandler { onHoveredChanged: stack.popups.setHovered(hovered) }
}
