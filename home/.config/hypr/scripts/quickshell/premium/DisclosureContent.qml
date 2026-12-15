import QtQuick
import QtQuick.Layouts
import "../"

Item {
    id: root
    MenuTheme { id: palette }
    property bool expanded: false
    default property alias content: layout.data
    property real animatedHeight: expanded ? layout.implicitHeight : 0
    implicitHeight: animatedHeight
    visible: expanded || animatedHeight > 0
    enabled: expanded
    clip: true
    opacity: expanded ? 1 : 0
    Behavior on animatedHeight { NumberAnimation { duration: expanded ? palette.motionPanel : palette.motionExit; easing.type: Easing.OutCubic } }
    Behavior on opacity { NumberAnimation { duration: palette.motionFast; easing.type: Easing.OutQuad } }
    ColumnLayout { id: layout; width: parent.width; spacing: 8 }
}
