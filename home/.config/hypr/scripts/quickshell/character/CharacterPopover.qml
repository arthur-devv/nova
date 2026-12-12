import QtQuick
import "../premium" as Premium
Premium.Panel {
    id: root
    title: "Nova Character"
    headerIcon: "character"
    sidebarLayout: true
    showBack: false
    resizable: true
    Shortcut {sequence:"F11";enabled:root.visible;onActivated:root.maximizeRequested()}
    property alias activeMode: dashboard.page
    CharacterDashboard {
        id: dashboard
        anchors.fill: parent
    }
}
