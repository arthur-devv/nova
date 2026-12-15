import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../" as Shell
Button {
 id:root
 required property var entry
 property bool interactive:false
 signal selected()
 Shell.MenuTheme {id:theme}
 readonly property string attribute:entry.attribute || entry.id
 readonly property color attributeColor:Shell.NovaColors.onyx ? theme.blue : entry.color || theme.blue
 implicitHeight:body.implicitHeight+32;padding:16;hoverEnabled:true;focusPolicy:interactive?Qt.StrongFocus:Qt.NoFocus
 Accessible.name:entry.name+", level "+entry.level+", "+entry.current+" of "+entry.required+" XP. View details"
 onClicked:if(interactive)selected()
 background:Rectangle {radius:theme.radiusCard;color:root.down?theme.surface1:Shell.NovaColors.onyx?theme.controlSurface(false,root.hovered&&root.interactive,false,false):root.hovered&&root.interactive?"#303641":"#272b33";border.width:root.visualFocus?2:1;border.color:root.visualFocus?theme.blue:Qt.alpha(root.attributeColor,root.hovered?0.45:0.18)}
 contentItem:ColumnLayout {id:body;spacing:12
  RowLayout {Layout.fillWidth:true;spacing:12
   Rectangle {Layout.preferredWidth:40;Layout.preferredHeight:40;radius:12;color:Qt.alpha(root.attributeColor,0.12)
    Image {anchors.centerIn:parent;width:24;height:24;source:"assets/"+root.attribute+".svg"}
   }
   NovaText {text:root.entry.name;Layout.fillWidth:true;font.weight:Font.DemiBold;font.pixelSize:Shell.UiPreferences.fontSize(17)}
   NovaText {text:"›";color:theme.subtext0;visible:root.interactive;font.pixelSize:Shell.UiPreferences.fontSize(23)}
  }
  RowLayout {Layout.fillWidth:true
   NovaText {text:"Level "+root.entry.level;heading:true;font.pixelSize:Shell.UiPreferences.fontSize(23);Layout.fillWidth:true}
   NovaText {text:Math.round((root.entry.fraction||0)*100)+"%";color:root.attributeColor;font.pixelSize:Shell.UiPreferences.fontSize(13)}
  }
  Rectangle {Layout.fillWidth:true;implicitHeight:7;radius:4;color:theme.surface1
   Rectangle {height:parent.height;width:parent.width*(root.entry.fraction||0);radius:4;color:root.attributeColor}
  }
  NovaText {Layout.fillWidth:true;muted:true;font.pixelSize:Shell.UiPreferences.fontSize(13);text:root.entry.required?root.entry.current+" / "+root.entry.required+" XP to level "+(root.entry.level+1):"Maximum level · "+root.entry.xp+" XP"}
 }
}
