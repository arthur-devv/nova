import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"
ShellRoot {
    MenuTheme {id:palette}
    Timer { interval:3000;running:true;onTriggered:Qt.quit() }
    Variants {
        model:Quickshell.screens
        PanelWindow {
            required property var modelData
            screen:modelData
            implicitWidth:360;implicitHeight:100;color:"transparent"
            exclusionMode:ExclusionMode.Ignore
            WlrLayershell.layer:WlrLayer.Overlay
            WlrLayershell.keyboardFocus:WlrKeyboardFocus.None
            mask:Region {}
            Rectangle { anchors.fill:parent;radius:palette.radiusPanel;color:palette.base;border.width:2;border.color:palette.blue;Text {font.family:"Inter";anchors.centerIn:parent;text:modelData.name;font.pixelSize:30;font.bold:true;color:palette.text} }
        }
    }
}
