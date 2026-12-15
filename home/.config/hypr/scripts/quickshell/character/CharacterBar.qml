import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../" as Shell
Button {
 id:root;signal openRequested();implicitWidth:90;implicitHeight:32;hoverEnabled:true;focusPolicy:Qt.StrongFocus
 Shell.MenuTheme {id:defaultTones}
 property var barTheme: null
 readonly property var theme: barTheme || defaultTones
 visible:Shell.CharacterStore.loaded&&Shell.CharacterStore.state.preferences.enabled
 readonly property var character:Shell.CharacterStore.state.character
 Accessible.name:"Nova Character, level "+character.level+", "+Shell.CharacterStore.state.pending+" pending suggestions"
 Keys.onReturnPressed:clicked()
 onClicked:openRequested()
 background:Rectangle {radius:10;color:root.hovered?theme.surface0:"transparent";border.width:root.visualFocus?2:0;border.color:theme.focusRing}
 contentItem:RowLayout {spacing:6
  CharacterAvatar {Layout.preferredWidth:22;Layout.preferredHeight:22;size:22;avatar:root.character.avatar}
  ColumnLayout {Layout.fillWidth:true;spacing:3
   NovaText {text:"Lv. "+root.character.level;font.pixelSize:Shell.UiPreferences.fontSize(12)}
   Rectangle {Layout.fillWidth:true;implicitHeight:3;radius:2;color:theme.surface1;Rectangle {height:3;width:parent.width*root.character.fraction;radius:2;color:theme.blue}}
  }
  Rectangle {visible:Shell.CharacterStore.state.pending>0;Layout.preferredWidth:5;Layout.preferredHeight:5;radius:3;color:theme.blue}
 }
}
