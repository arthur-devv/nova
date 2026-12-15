import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../"
import "../premium" as Premium
import "DayAgenda.js" as DayAgenda
Premium.Panel {
 activityPending: CalendarService.busy
 id:root;title:"Upcoming events";subtitle:"";headerIcon:"calendar";accentColor:theme.blue
 showHeader:true
 panelColor: root.theme.panel
 radius:theme.radiusPanel
 border.width:1
 TapHandler {acceptedButtons:Qt.RightButton;onTapped:agendaMenu.popup()}
 AuroraMenu {
  id:agendaMenu
  AuroraMenuItem {text:"Calendar";onTriggered:root.open("monthcalendar")}
  AuroraMenuItem {text:"Refresh events";onTriggered:CalendarService.refresh(false)}
  AuroraMenuItem {text:"Close";onTriggered:root.close()}
 }
 property double nowMs:Date.now()
 readonly property var events:DayAgenda.ordered(CalendarService.events.filter(e=>new Date(e.end).getTime()>nowMs))
 readonly property var overview:DayAgenda.overview(events,nowMs)
 readonly property var featured:overview.current.length?overview.current[0]:overview.next||events[0]||null
 readonly property var later:events.filter(e=>e!==featured)
 function timeLabel(e){return e.allDay?"All day":Qt.formatDateTime(new Date(e.start),"HH:mm")+" – "+Qt.formatDateTime(new Date(e.end),new Date(e.start).toDateString()===new Date(e.end).toDateString()?"HH:mm":"d MMM HH:mm");}
 function dayLabel(e){let day=new Date(e.start),today=new Date(nowMs);if(day.toDateString()===today.toDateString())return "Today";let next=new Date(today);next.setDate(next.getDate()+1);return day.toDateString()===next.toDateString()?"Tomorrow":Qt.formatDateTime(day,"ddd, d MMM");}
 Timer {interval:1000;running:root.visible;repeat:true;onTriggered:root.nowMs=Date.now()}
 Component.onCompleted:CalendarService.refresh(false)
 ColumnLayout {anchors.fill:parent;spacing:14
 RowLayout {Layout.fillWidth:true;spacing:8
  Text {Layout.fillWidth:true;text:root.overview.current.length?"Currently doing":"Coming up";color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:18;font.weight:Font.DemiBold}
  Text {text:Qt.formatDateTime(new Date(root.nowMs),"HH:mm");color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:14}
 }
 Premium.MenuCard {visible:!!root.featured;Layout.fillWidth:true;Layout.preferredHeight:featuredText.implicitHeight+28;padding:14;tinted:false;accent:root.theme.blue;radius:14;color:root.theme.cardHighlight;border.width:0
 ColumnLayout {id:featuredText;anchors.left:parent.left;anchors.right:parent.right;spacing:4
 RowLayout {spacing:8
 Rectangle {Layout.preferredWidth:26;Layout.preferredHeight:26;radius:8;color:root.theme.selection
 Text {anchors.centerIn:parent;text:"󰃭";font.family:"Iosevka Nerd Font";font.pixelSize:17;color:"white"}}
 Premium.SectionLabel {text:root.overview.current.length?"NOW":"UP NEXT";font.pixelSize:root.theme.typeDetail;color:root.theme.subtext0}
 }
 Text {Layout.fillWidth:true;text:root.featured?root.featured.summary||"Untitled event":"";textFormat:Text.PlainText;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;font.family:UiPreferences.fontFamily;font.pixelSize:20;font.weight:Font.DemiBold;color:root.theme.text}
 Text {Layout.fillWidth:true;text:root.featured?root.dayLabel(root.featured)+" · "+root.timeLabel(root.featured):"";font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeBody;color:root.theme.subtext0;wrapMode:Text.WordWrap}
 Text {visible:root.overview.current.length>1;Layout.fillWidth:true;text:(root.overview.current.length-1)+" other overlapping appointments";font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail;color:root.theme.subtext0;wrapMode:Text.WordWrap}
 }}
 Text {visible:root.later.length>0;text:"Next events";font.family:UiPreferences.fontFamily;font.pixelSize:14;font.weight:Font.DemiBold;color:root.theme.subtext0}
 ListView {id:list;Layout.fillWidth:true;Layout.fillHeight:true;clip:true;spacing:8;model:root.later;ScrollBar.vertical:MenuScrollBar {}
 delegate:Premium.MenuCard {required property var modelData;width:list.width-12;implicitHeight:eventText.implicitHeight+24;padding:12;radius:12;color:root.theme.cardHighlight;border.width:0
 ColumnLayout {id:eventText;anchors.left:parent.left;anchors.right:parent.right;spacing:8
 Text {Layout.fillWidth:true;text:root.dayLabel(modelData)+" · "+root.timeLabel(modelData);font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail;color:root.theme.subtext0;wrapMode:Text.WordWrap}
 Text {Layout.fillWidth:true;text:modelData.summary||"Untitled event";textFormat:Text.PlainText;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeBody;font.weight:Font.DemiBold;color:root.theme.text}
 Text {visible:!!modelData.location;Layout.fillWidth:true;text:modelData.location||"";textFormat:Text.PlainText;wrapMode:Text.WordWrap;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail;color:root.theme.subtext0}
 }}
 Premium.MenuEmptyState {anchors.fill:parent;visible:!root.featured;iconName:"calendar";title:CalendarService.loaded?"No upcoming events":"Loading calendar";detail:CalendarService.loaded?"Your next appointment will appear here.":"Checking saved appointments…"}
 }
 // Footer: today's date and the live clock. nowMs already ticks every second
 // while the panel is open, so this needs no timer of its own.
 Rectangle {Layout.fillWidth:true;Layout.preferredHeight:1;color:Qt.alpha(root.theme.text,0.07)}
 RowLayout {Layout.fillWidth:true;spacing:8
 Text {objectName:"agendaDate";Layout.fillWidth:true;text:Qt.formatDateTime(new Date(root.nowMs),"dddd, d MMMM");textFormat:Text.PlainText;elide:Text.ElideRight;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody;color:root.theme.subtext0}
 Text {visible:false;objectName:"agendaClock";text:Qt.formatDateTime(new Date(root.nowMs),"HH:mm");textFormat:Text.PlainText;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:14;font.weight:Font.DemiBold;color:root.theme.text}
 }
 }
}
