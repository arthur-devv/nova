import QtQuick
import QtQuick.Controls
import "../"
CheckBox {
    id: control
    focusPolicy:Qt.StrongFocus
    implicitHeight: Math.max(52,contentItem.implicitHeight+16)
    spacing: 12
    hoverEnabled:true
    opacity:enabled?1:colors.disabledOpacity
    background:Rectangle {
        radius:colors.radiusControl
        color:colors.controlSurface(control.down,control.hovered,false,true)
        Behavior on color { ColorAnimation { duration: colors.motionFast; easing.type: Easing.OutQuad } }
        border.width:control.visualFocus?2:0
        border.color:colors.focusRing
    }
    MenuTheme { id: colors }
    indicator: Rectangle {
        x: control.width-control.rightPadding-width; y: (control.height-height)/2
        width: 38; height: 22; radius: 11
        color: !control.enabled ? colors.surface0 : control.checked ? colors.blue : colors.surface2
        Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion?0:colors.motionFast}}
        border.width: 1
        border.color: control.checked ? colors.blue : colors.controlOutline
        Rectangle { x: control.checked ? 18 : 2; y: 2; width: 18; height: 18; radius: 9; color: control.checked ? colors.onAccent : colors.text; Behavior on x { NumberAnimation { duration: UiPreferences.reducedMotion ? 0 : colors.motionFast; easing.type:Easing.OutCubic } } }
    }
    contentItem: Text {
        text: control.text; textFormat: Text.PlainText; font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing; font.pixelSize:colors.typeBody
        color: control.enabled ? colors.text : colors.subtext0
        verticalAlignment: Text.AlignVCenter; leftPadding: 0; rightPadding: control.indicator.width+control.spacing
        wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight
    }
}
