import QtQuick
import QtQuick.Layouts
import "../"

Item {
    id: root
    property bool expanded: false
    default property alias content: layout.data
    property real animatedHeight: expanded ? layout.implicitHeight : 0
    implicitHeight: animatedHeight
    visible: expanded || animatedHeight > 0
    enabled: expanded
    clip: true
    opacity: expanded ? 1 : 0
    Behavior on animatedHeight { NumberAnimation { duration: UiPreferences.reducedMotion ? 0 : 180; easing.type: Easing.OutCubic } }
    Behavior on opacity { NumberAnimation { duration: UiPreferences.reducedMotion ? 0 : 150 } }
    ColumnLayout { id: layout; width: parent.width; spacing: 8 }
}
