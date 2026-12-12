import QtQuick
import "../" as Shell

// Base for every interactive bar element: keyboard focus with a ring, selected
// state, 500 ms hover tooltip, accessible name and a minimum 32 px hit target.
Item {
    id: root
    objectName: "barItem"
    default property alias content: holder.data
    property string name: ""
    property string tooltipText: ""
    property bool selected: false
    property real padding: Shell.NovaScale.px(6)
    property real cornerRadius: Shell.NovaScale.radius("control")
    property color baseColor: "transparent"       // resting fill (the agenda pill)
    property color outlineColor: "transparent"    // resting 1 px outline
    property real itemHeight: Shell.NovaScale.px(32)
    readonly property bool hovered: mouse.containsMouse
    readonly property bool focusRingVisible: ring.visible
    readonly property bool tooltipVisible: tipShown
    property bool tipShown: false
    property int tooltipDelay: 500
    signal clicked(int button)

    implicitWidth: Math.max(Shell.NovaScale.px(32), holder.childrenRect.width + 2 * padding)
    implicitHeight: itemHeight
    width: implicitWidth
    height: implicitHeight
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: name
    Accessible.focusable: true
    Accessible.onPressAction: root.clicked(Qt.LeftButton)

    Keys.onReturnPressed: root.clicked(Qt.LeftButton)
    Keys.onEnterPressed: root.clicked(Qt.LeftButton)
    Keys.onSpacePressed: root.clicked(Qt.LeftButton)

    onHoveredChanged: {
        if (hovered && tooltipText.length > 0) tipTimer.restart()
        else { tipTimer.stop(); tipShown = false }
    }
    onVisibleChanged: if (!visible) { tipTimer.stop(); tipShown = false }

    // Hover delay: a one-shot pause, not a polling timer.
    SequentialAnimation {
        id: tipTimer
        objectName: "tooltipDelayAnimation"
        PauseAnimation { duration: root.tooltipDelay }
        ScriptAction { script: root.tipShown = root.hovered }
    }

    Rectangle {
        anchors.fill: parent
        radius: root.cornerRadius
        color: root.selected ? Qt.alpha(Shell.NovaColors.accent, 0.22)
             : root.hovered ? Qt.alpha(Shell.NovaColors.textPrimary, 0.09) : root.baseColor
        border.width: root.selected || root.outlineColor.a > 0 ? 1 : 0
        border.color: root.selected ? Qt.alpha(Shell.NovaColors.accent, 0.55) : root.outlineColor
    }
    Rectangle {
        id: ring
        objectName: "focusRing"
        anchors.fill: parent
        radius: root.cornerRadius
        color: "transparent"
        border.width: 2
        border.color: Shell.NovaColors.focusRing
        visible: root.activeFocus
    }

    Item {
        id: holder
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

    Loader {
        active: root.tipShown
        sourceComponent: Shell.BarTooltip {
            targetItem: root
            text: root.tooltipText
            hovering: true
            Component.onCompleted: ready = true   // our own 500 ms delay already ran
        }
    }
}
