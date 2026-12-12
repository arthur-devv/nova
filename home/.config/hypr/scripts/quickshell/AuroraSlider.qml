import QtQuick
import QtQuick.Controls
Slider {
    id: control
    property bool wideTrack: false
    property color accentColor:palette.blue
    property int motionDuration:palette.motionFast
    MenuTheme { id: palette }
    implicitWidth: horizontal ? 160 : 48
    implicitHeight: horizontal ? 48 : 160
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    opacity: enabled ? 1 : palette.disabledOpacity
    background: Rectangle {
        x: control.horizontal ? control.leftPadding : (control.width-width)/2
        y: control.horizontal ? (control.height-height)/2 : control.topPadding
        width: control.horizontal ? control.availableWidth : 6
        height: control.horizontal ? (control.wideTrack ? 12 : 6) : control.availableHeight
        radius: control.wideTrack ? 6 : 3; color: palette.surface2
        Rectangle {
            x: control.horizontal && control.mirrored ? parent.width-width : 0
            y: control.horizontal ? 0 : parent.height-height
            width: control.horizontal ? control.position*parent.width : parent.width
            height: control.horizontal ? parent.height : control.position*parent.height
            radius: control.wideTrack ? 6 : 3; color: control.accentColor
        }
    }
    handle: Rectangle {
        x: control.horizontal ? control.leftPadding+control.visualPosition*(control.availableWidth-width) : (control.width-width)/2
        y: control.horizontal ? (control.height-height)/2 : control.topPadding+control.visualPosition*(control.availableHeight-height)
        implicitWidth: control.wideTrack ? 16 : 22; implicitHeight: implicitWidth; radius: implicitWidth / 2
        color: control.pressed ? control.accentColor : palette.text
        border.width: control.visualFocus ? 2 : 1
        border.color: control.visualFocus ? palette.focusRing : Qt.alpha(palette.crust,0.25)
        Rectangle {
            anchors.fill:parent;anchors.margins:-4;radius:parent.radius+4
            visible:control.visualFocus||control.hovered; color:"transparent"
            border.width:control.visualFocus?2:1;border.color:control.visualFocus?palette.focusRing:Qt.alpha(control.accentColor,0.35)
        }
        scale: control.pressed ? 1.1 : control.hovered ? 1.04 : 1
        Behavior on scale {NumberAnimation {duration:UiPreferences.reducedMotion ? 0 : control.motionDuration}}
    }
}
