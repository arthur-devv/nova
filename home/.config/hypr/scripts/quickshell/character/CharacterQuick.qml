import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../" as Shell
import "../premium" as Premium
Premium.Panel {
 id:root;title:"Character";headerIcon:"character";showBack:false;accentColor:theme.blue
 readonly property var st:Shell.CharacterStore.state
 ColumnLayout {anchors.fill:parent;spacing:16
  RowLayout {Layout.fillWidth:true;spacing:14
   CharacterAvatar {avatar:root.st.character.avatar;size:54;Layout.preferredWidth:54;Layout.preferredHeight:54}
   ColumnLayout {Layout.fillWidth:true;spacing:4
    NovaText {Layout.fillWidth:true;text:root.st.character.title;heading:true;font.pixelSize:Shell.UiPreferences.fontSize(20)}
    NovaText {text:root.st.character.name+" · Level "+root.st.character.level;muted:true;font.pixelSize:Shell.UiPreferences.fontSize(13)}
   }
  }
  Rectangle {Layout.fillWidth:true;implicitHeight:6;radius:3;color:root.theme.surface1;Rectangle {height:parent.height;width:parent.width*root.st.character.fraction;radius:3;color:root.theme.blue}}
  NovaText {Layout.fillWidth:true;muted:true;font.pixelSize:Shell.UiPreferences.fontSize(13);text:root.st.character.required?root.st.character.remaining+" XP to level "+(root.st.character.level+1):"Maximum level reached"}
  Rectangle {Layout.fillWidth:true;implicitHeight:1;color:root.theme.outline}
  NovaText {text:"Pending suggestions · "+root.st.pending;heading:true;font.pixelSize:Shell.UiPreferences.fontSize(17)}
  ScrollView {id:suggestions;objectName:"characterSuggestions";Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumHeight:0;Layout.preferredHeight:0;clip:true;contentWidth:availableWidth
   ScrollBar.vertical:Shell.MenuScrollBar {height:parent.height}
   ColumnLayout {width:suggestions.availableWidth;spacing:10
    NovaText {visible:!root.st.pending;Layout.fillWidth:true;muted:true;font.pixelSize:Shell.UiPreferences.fontSize(14);text:"You're all caught up. New suggestions will appear here for your review."}
    Repeater {model:root.st.activities.filter(a=>a.status==="pending").slice(0,3)
     Rectangle {required property var modelData;Layout.fillWidth:true;implicitHeight:row.implicitHeight+24;radius:root.theme.radiusCard;color:root.theme.surface0
      ColumnLayout {id:row;anchors{left:parent.left;right:parent.right;top:parent.top;margins:12} spacing:6
       NovaText {Layout.fillWidth:true;text:modelData.title;font.pixelSize:Shell.UiPreferences.fontSize(14);font.weight:Font.DemiBold}
       NovaText {Layout.fillWidth:true;text:Shell.CharacterStore.skillName(modelData.skill)+" · "+modelData.xp+" XP";font.pixelSize:Shell.UiPreferences.fontSize(12);muted:true}
      }
     }
    }
   }
  }
  Premium.PanelButton {objectName:"characterReviewSuggestions";visible:root.st.pending>0;Layout.fillWidth:true;label:"Review suggestions";quiet:true;onClicked:Shell.CharacterStore.launch("Activity")}
  Premium.PanelButton {objectName:"characterOpenDashboard";Layout.fillWidth:true;label:"Open Character";accented:true;onClicked:Shell.CharacterStore.launch()}
 }
}
