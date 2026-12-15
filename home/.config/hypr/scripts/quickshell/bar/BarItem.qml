import QtQuick
import "../" as Shell

// Base for every interactive bar element: keyboard focus with a ring, selected
// state, accessible name and a minimum 32 px hit target. Hovering shows no
// label: tooltipText is read out by screen readers as the item's description.
Item {
    id: root
    objectName: "barItem"
    default property alias content: holder.data
    property string name: ""
    property string tooltipText: ""
    property var colors: Shell.NovaColors
    property bool selected: false
    property real padding: Shell.NovaScale.px(6)
    property real cornerRadius: Shell.NovaScale.radius("control")
    property color baseColor: "transparent"       // resting fill (the agenda pill)
    property color outlineColor: "transparent"    // resting 1 px outline
    property real itemHeight: Shell.NovaScale.px(32)
    readonly property int feedbackTime: Shell.NovaScale.motion("fast")
    readonly property bool hovered: mouse.containsMouse
    readonly property bool focusRingVisible: ring.visible
    signal clicked(int button)

    implicitWidth: Math.max(Shell.NovaScale.px(32), holder.childrenRect.width + 2 * padding)
    implicitHeight: itemHeight
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: name
    Accessible.description: tooltipText
    Accessible.focusable: true
    Accessible.onPressAction: root.clicked(Qt.LeftButton)

    Keys.onReturnPressed: root.clicked(Qt.LeftButton)
    Keys.onEnterPressed: root.clicked(Qt.LeftButton)
    Keys.onSpacePressed: root.clicked(Qt.LeftButton)

    Rectangle {
        anchors.fill: parent
        radius: root.cornerRadius
        color: root.selected ? Qt.alpha(root.colors.accent, 0.22)
             : root.hovered ? Qt.alpha(root.colors.textPrimary, 0.09) : root.baseColor
        Behavior on color { ColorAnimation { duration: root.feedbackTime; easing.type: Easing.OutQuad } }
        border.width: root.selected || root.outlineColor.a > 0 ? 1 : 0
        border.color: root.selected ? Qt.alpha(root.colors.accent, 0.55) : root.outlineColor
    }
    Rectangle {
        id: ring
        objectName: "focusRing"
        anchors.fill: parent
        radius: root.cornerRadius
        color: "transparent"
        border.width: 2
        border.color: root.colors.focusRing
        visible: root.activeFocus
    }

    Item {
        id: holder
        // Keep the mouse target stationary even during a quick repeat click.
        scale: root.feedbackTime && mouse.pressed ? 0.95 : 1
        Behavior on scale {
            NumberAnimation {
                duration: mouse.pressed ? Math.round(root.feedbackTime / 2) : root.feedbackTime
                easing.type: Easing.OutCubic
            }
        }
        anchors.centerIn: parent
        width: childrenRect.width
        height: childrenRect.height
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        onClicked: mouse => root.clicked(mouse.button)
    }
}
