import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
MenuItem {
 id:root
 MenuTheme {id:theme}
 property string keyHint:""
 property bool dangerous:false
 implicitHeight:Math.max(theme.buttonHeight,caption.implicitHeight+20)
 implicitWidth:Math.max(264,Math.min(560,caption.implicitWidth+hint.implicitWidth+52))
 padding:10
 hoverEnabled:true
 Accessible.name:text
 Accessible.description:keyHint
 AuroraToolTip {visible:(root.hovered||root.visualFocus) && caption.truncated;text:root.text}
 contentItem:RowLayout {
 spacing:20
 Text {id:caption;Layout.fillWidth:true;Layout.minimumWidth:0;elide:Text.ElideRight;text:root.text;textFormat:Text.PlainText;font.family:UiPreferences.fontFamily;font.pixelSize:theme.typeBody;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;color:!root.enabled?theme.subtext1:root.dangerous?theme.red:theme.text}
 Text {id:hint;Layout.fillWidth:false;Layout.minimumWidth:implicitWidth;visible:text!=="";text:root.keyHint;textFormat:Text.PlainText;font.family:UiPreferences.fontFamily;font.pixelSize:theme.typeDetail;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;color:theme.subtext1}
 }
 background:Rectangle {radius:theme.radiusControl;color:theme.controlSurface(root.down,root.hovered,root.highlighted,true);border.width:root.visualFocus?2:root.highlighted&&UiPreferences.highContrast?1:0;border.color:root.visualFocus?theme.focusRing:Qt.alpha(theme.blue,0.28);Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion?0:theme.motionFast}}}
}
