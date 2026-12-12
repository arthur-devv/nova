import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../"
Panel {
 property bool confirmClear:false
 onVisibleChanged:if(!visible)confirmClear=false
 id:root;title:"Notification controls";subtitle:"";headerIcon:"notifications";accentColor:theme.blue;showBack:false
 ScrollView {id:scroll;anchors.left:parent.left;anchors.right:parent.right;anchors.top:parent.top;anchors.bottom:clearArea.top;anchors.bottomMargin:20;contentWidth:availableWidth;clip:true;ScrollBar.vertical:MenuScrollBar {}
 ColumnLayout {width:scroll.availableWidth;spacing:20
 MenuCard {Layout.fillWidth:true;tinted:true;accent:root.accentColor;Layout.preferredHeight:stateBody.implicitHeight+40
 ColumnLayout {id:stateBody;anchors.left:parent.left;anchors.right:parent.right;spacing:8
 Text {Layout.fillWidth:true;text:AuroraControl.dndEnabled?"Popups paused":"Popups allowed";font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeSection;font.weight:Font.DemiBold;color:root.theme.text}
 Text {Layout.fillWidth:true;text:AuroraControl.quietEnabled?"Do Not Disturb is keeping popups silent.":AuroraControl.preferences.silenceUntil>0?"Resumes at "+Qt.formatDateTime(new Date(AuroraControl.preferences.silenceUntil),"HH:mm"):"Your messages remain available in notification history.";wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeBody;color:root.theme.subtext0}
 }}
 SectionLabel {text:"Pause popups"}
 RowLayout {Layout.fillWidth:true;spacing:12
 PanelButton {Layout.fillWidth:true;label:"30 minutes";enabled:!AuroraControl.quietEnabled;onClicked:{AuroraControl.silence("30");root.close();}}
 PanelButton {Layout.fillWidth:true;label:"1 hour";enabled:!AuroraControl.quietEnabled;onClicked:{AuroraControl.silence("60");root.close();}}
 }
 PanelButton {objectName:"silenceNotifications";Layout.fillWidth:true;label:AuroraControl.dndEnabled?"Resume popups":"Pause until I resume";accented:true;accentColor:root.accentColor;enabled:!AuroraControl.quietEnabled;onClicked:{AuroraControl.silence(AuroraControl.dndEnabled?"off":"on");root.close();}}
 MenuCard {Layout.fillWidth:true;Layout.preferredHeight:historyBody.implicitHeight+24;padding:12
 ColumnLayout {id:historyBody;anchors.left:parent.left;anchors.right:parent.right;spacing:4
 NavigationRow {Layout.fillWidth:true;title:"Notification history";detail:"Read saved messages";iconName:"notifications";onClicked:root.open("notifications")}
 NavigationRow {Layout.fillWidth:true;title:"Notification settings";detail:"Popup appearance and behaviour";iconName:"settings";onClicked:root.open("settings","notifications")}
 }}

 }
 }
 ColumnLayout {id:clearArea;anchors.left:parent.left;anchors.right:parent.right;anchors.bottom:parent.bottom;spacing:12
 Text {visible:root.confirmClear;Layout.fillWidth:true;text:"Clear all saved notifications?";wrapMode:Text.WordWrap;color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeBody}
 PanelButton {visible:!root.confirmClear;Layout.fillWidth:true;objectName:"clearNotifications";label:"Clear saved notifications";dangerous:true;enabled:!!root.notifModel&&root.notifModel.count>0;onClicked:root.confirmClear=true}
 RowLayout {visible:root.confirmClear;Layout.fillWidth:true;spacing:12
 PanelButton {Layout.fillWidth:true;objectName:"cancelClearNotifications";label:"Cancel";onClicked:root.confirmClear=false}
 PanelButton {Layout.fillWidth:true;objectName:"confirmClearNotifications";label:"Clear all";dangerous:true;enabled:!!root.notifModel&&root.notifModel.count>0;onClicked:{root.confirmClear=false;DesktopNavigation.navigate("clear-notifications");AuroraFeedback.show("Notifications cleared");root.close();}}
 }
 }
}
