import QtQuick
import QtQuick.Controls
import "../"
Button {
    id:root
    MenuTheme {id:palette}
    // Optional popup scaling; ordinary controls keep their existing size.
    property real uiScale:1.0
    property string label:""
    property bool accented:false
    property bool selected:false
    property color accentColor:palette.blue
    property bool quiet:false
    property bool dangerous:false
    property int motionDuration:palette.motionFast
    text:label
    implicitHeight:palette.buttonHeight*uiScale
    implicitWidth:Math.max(64*uiScale,caption.implicitWidth+leftPadding+rightPadding)
    leftPadding:palette.spaceMedium*uiScale;rightPadding:palette.spaceMedium*uiScale
    hoverEnabled:true
    opacity:enabled?1:palette.disabledOpacity
    focusPolicy:Qt.StrongFocus
    Keys.onDownPressed:event=>{nextItemInFocusChain().forceActiveFocus();event.accepted=true}
    Keys.onUpPressed:event=>{nextItemInFocusChain(false).forceActiveFocus();event.accepted=true}
    Keys.onReturnPressed:event=>{if(enabled)clicked();event.accepted=true}
    Keys.onEnterPressed:event=>{if(enabled)clicked();event.accepted=true}
    AuroraToolTip {objectName:"buttonLabelTooltip";visible:(root.hovered || root.visualFocus) && caption.truncated;text:root.label}
    Accessible.name:label
    contentItem:Text {id:caption;text:root.label;textFormat:Text.PlainText;elide:Text.ElideRight;color:root.dangerous?palette.red:root.selected?palette.sapphire:root.accented?AuroraTheme.onAccent(root.accentColor):palette.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:palette.buttonTextSize*root.uiScale;font.weight:root.accented||root.selected?Font.DemiBold:Font.Medium;horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter}
    background:Rectangle {
        id:buttonSurface
        scale: root.down && !UiPreferences.reducedMotion ? 0.985 : 1
        Behavior on scale { NumberAnimation { duration: root.down ? root.motionDuration / 2 : root.motionDuration; easing.type: Easing.OutCubic } }
        radius:palette.buttonRadius*root.uiScale
        color:root.selected?palette.controlSurface(root.down,root.hovered,true,root.quiet):root.accented?(root.down?Qt.darker(root.accentColor,1.08):root.hovered?Qt.lighter(root.accentColor,1.08):root.accentColor):palette.controlSurface(root.down,root.hovered,false,root.quiet)
        border.width: root.visualFocus ? 2 : UiPreferences.highContrast || root.selected || (!root.quiet && !root.accented) ? 1 : 0
        border.color: root.visualFocus ? palette.focusRing : UiPreferences.highContrast ? palette.outline
            : root.selected ? Qt.alpha(root.accentColor, 0.32) : root.hovered ? palette.hoverOutline : palette.cardOutline
        Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion?0:root.motionDuration;easing.type:Easing.OutQuad}}
    }
}
