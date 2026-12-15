import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../"
Rectangle {
 id:root
 property string title:""
 property string description:""
 property string iconName:"settings"
 property bool checked:false
 signal toggled(bool value)
 MenuTheme {id:palette}
 TextMetrics {id:stateWidth;text:"Off";font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:palette.typeDetail;font.weight:Font.Medium}
 implicitHeight:Math.max(72,labels.implicitHeight+20)
 radius:palette.radiusCard;color:palette.cardHighlight
 Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion?0:palette.motionFast}}
 border.width:clickTarget.visualFocus?2:1;border.color:clickTarget.visualFocus?palette.focusRing:clickTarget.hovered?palette.hoverOutline:palette.cardOutline
 Button {
  id:clickTarget;objectName:root.objectName+"-toggle";anchors.fill:parent;padding:10;focusPolicy:Qt.StrongFocus;hoverEnabled:true
  Accessible.name:root.title+", "+(root.checked?"On":"Off");Accessible.description:root.description;Accessible.role:Accessible.CheckBox;Accessible.checkable:true;Accessible.checked:root.checked
  onClicked:root.toggled(!root.checked)
  Keys.onReturnPressed:clicked()
  Keys.onEnterPressed:clicked()
  background:Rectangle {radius:palette.radiusCard;color:clickTarget.down?Qt.alpha(palette.text,0.075):clickTarget.hovered?Qt.alpha(palette.text,0.035):"transparent"
   Behavior on color { ColorAnimation { duration: palette.motionFast; easing.type: Easing.OutQuad } }
  }
  contentItem:RowLayout {spacing:10
   Rectangle {Layout.preferredWidth:32;Layout.preferredHeight:32;radius:10;color:palette.iconWell
    AuroraIcon {anchors.centerIn:parent;iconName:root.iconName;width:palette.iconNavigation;height:palette.iconNavigation}
   }
   ColumnLayout {id:labels;Layout.fillWidth:true;Layout.minimumWidth:0;spacing:4
    Text {Layout.fillWidth:true;Layout.minimumWidth:0;text:root.title;textFormat:Text.PlainText;color:palette.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:palette.typeBody;font.weight:Font.Medium;wrapMode:Text.Wrap;lineHeight:UiPreferences.lineHeight}
    Text {Layout.fillWidth:true;Layout.minimumWidth:0;visible:text!=="";text:root.description;textFormat:Text.PlainText;color:palette.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:palette.typeDetail;wrapMode:Text.Wrap;lineHeight:UiPreferences.lineHeight}
   }
   Text {text:root.checked?"On":"Off";color:root.checked?palette.text:palette.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:palette.typeDetail;font.weight:Font.Medium;Layout.preferredWidth:Math.max(28,stateWidth.width)}
   Rectangle {Layout.preferredWidth:44;Layout.preferredHeight:26;radius:13;color:root.checked?palette.blue:palette.surface2;Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion?0:palette.motionFast}} border.width:root.checked?0:1;border.color:palette.controlOutline
    Rectangle {x:root.checked?20:3;y:3;width:20;height:20;radius:10;color:palette.text;border.width:1;border.color:Qt.alpha(palette.crust,0.15);Behavior on x {NumberAnimation {duration:UiPreferences.reducedMotion?0:palette.motionFast;easing.type:Easing.OutCubic}}}
   }
  }
 }
}
