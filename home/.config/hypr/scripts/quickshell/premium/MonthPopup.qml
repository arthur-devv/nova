import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../"
import Quickshell
import "../calendar/DayAgenda.js" as DayAgenda
Panel {
 activityPending: CalendarService.busy
 id:root
 readonly property color calendarColor:theme.blue
 property bool dashboardMode:false
 headerIcon:"calendar";accentColor:theme.blue;title:dashboardMode?"Your day":"Calendar"
 property date today:new Date()
 property date month:new Date(today.getFullYear(),today.getMonth(),1)
 property date selected:today
 property var detail:null
 property bool editing:false
 property bool settingsOpen:false
 function eventColor(e) {
     if (!e.localId) return theme.subtext0
     return e.calendar === "Work" ? theme.green : e.calendar === "Study" ? theme.mauve : theme.blue
 }
 function edit(item) {
     editing = true
     editor.begin(selected, item)
 }
 function eventsOn(d) {
     let start = new Date(d.getFullYear(),d.getMonth(),d.getDate())
     let end = new Date(d.getFullYear(),d.getMonth(),d.getDate()+1)
     return CalendarService.events.filter(e => new Date(e.start)<end && new Date(e.end)>start)
 }
 onMonthChanged: CalendarService.viewMonth(month)
 headerActions: [
     PanelButton { label:"Upcoming"; enabled:!root.editing; quiet:true; onClicked:root.open("agenda") },
     PanelButton { label:"+ New event"; objectName:"newEvent"; accented:true; enabled:!root.editing; onClicked:{root.settingsOpen=false;root.edit(null)} }
 ]
 subtitle:Qt.formatDateTime(today,"dddd, d MMMM yyyy")
 readonly property var selectedEvents:DayAgenda.ordered(CalendarService.events.filter(e=>new Date(e.start)<new Date(selected.getFullYear(),selected.getMonth(),selected.getDate()+1)&&new Date(e.end)>new Date(selected.getFullYear(),selected.getMonth(),selected.getDate())))
 readonly property var dayOverview:DayAgenda.overview(selectedEvents,today.getTime())
 readonly property bool isToday:sameDay(selected,today)
 function focusAgenda(){
  if(!dashboardMode||!isToday||detail)return;
  Qt.callLater(()=>{if(agenda.count>0)agenda.positionViewAtIndex(DayAgenda.focusIndex(selectedEvents,today.getTime()),ListView.Beginning);});
 }
 onSelectedEventsChanged:focusAgenda()
 onSelectedChanged:focusAgenda()
 function sameDay(a,b){return a.toDateString()===b.toDateString();}
 function cellDate(i){let offset=(new Date(month.getFullYear(),month.getMonth(),1).getDay()+6)%7;return new Date(month.getFullYear(),month.getMonth(),1-offset+i);}
 function select(d,focusDay){selected=d;detail=null;month=new Date(d.getFullYear(),d.getMonth(),1);if(focusDay)Qt.callLater(()=>{for(let i=0;i<42;i++){let item=days.itemAt(i);if(item&&sameDay(item.dayDate,d)){item.forceActiveFocus();break;}}});}
 function shift(n){select(new Date(selected.getFullYear(),selected.getMonth(),selected.getDate()+n),true);}
 function moveMonth(n){select(new Date(month.getFullYear(),month.getMonth()+n,1),true);}
 function timeLabel(e){if(!e.allDay&&!sameDay(new Date(e.start),new Date(e.end)))return Qt.formatDateTime(new Date(e.start),"d MMM HH:mm")+" – "+Qt.formatDateTime(new Date(e.end),"d MMM HH:mm");return e.allDay?"All day":Qt.formatDateTime(new Date(e.start),"HH:mm")+" – "+Qt.formatDateTime(new Date(e.end),"HH:mm");}
 Component.onCompleted:{CalendarService.viewMonth(month);CalendarService.refresh(false)}
 Timer{interval:root.dashboardMode?1000:60000;running:root.visible;repeat:true;onTriggered:root.today=new Date()}
 RowLayout {
 anchors { top:parent.top;left:parent.left;right:parent.right }
 height:108;visible:root.dashboardMode;spacing:20
 ColumnLayout {
 Layout.fillWidth:true;spacing:2
 Text{text:Qt.formatDateTime(root.today,"HH:mm");color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:52;font.weight:Font.DemiBold}
 Text{text:"Clock and daily agenda";color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody}
 }
 ColumnLayout {
 Layout.preferredWidth:Math.min(460,calendarRow.width*0.5);Layout.minimumWidth:0;spacing:6
 Text{Layout.fillWidth:true;text:!root.isToday?"Viewing "+Qt.formatDateTime(root.selected,"d MMMM"):root.dayOverview.current.length?"Now · "+(root.dayOverview.current[0].summary||"Event")+(root.dayOverview.current.length>1?" + "+(root.dayOverview.current.length-1)+" more":""):"No timed event right now";textFormat:Text.PlainText;elide:Text.ElideRight;color:root.dayOverview.current.length&&root.isToday?root.calendarColor:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody;font.weight:Font.DemiBold}
 Text{Layout.fillWidth:true;text:root.dayOverview.next?"Next · "+Qt.formatDateTime(new Date(root.dayOverview.next.start),"HH:mm")+" · "+(root.dayOverview.next.summary||"Event"):"No more timed events "+(root.isToday?"today":"on this day");textFormat:Text.PlainText;elide:Text.ElideRight;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
 RowLayout{Layout.fillWidth:true;spacing:8
 PanelButton{Layout.fillWidth:true;label:"Upcoming events";onClicked:root.open("agenda")}
 PanelButton{Layout.fillWidth:true;label:"Timer";onClicked:root.open("clock")}
 }
 }
 }
 RowLayout {
 id:calendarRow
 anchors.fill:parent;anchors.topMargin:root.dashboardMode?128:0;spacing:root.theme.spaceMedium
 ColumnLayout {
 objectName:"calendarMonth";enabled:!root.editing
 Layout.preferredWidth:Math.max(260,calendarRow.width*0.45);Layout.minimumWidth:Layout.preferredWidth;Layout.maximumWidth:Layout.preferredWidth;Layout.fillHeight:true;spacing:root.theme.spaceMedium
 RowLayout {
 Layout.fillWidth:true;spacing:root.theme.spaceSmall
 Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;maximumLineCount:2;text:Qt.formatDateTime(root.month,"MMMM yyyy");color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeSection;font.weight:Font.DemiBold}
 PanelButton{objectName:"calendarToday";enabled:!root.isToday;label:"Today";quiet:true;onClicked:root.select(new Date(),true)}
 PanelButton{objectName:"calendarPreviousMonth";contentItem:AuroraIcon {iconName:"bar-chevron-down";colored:false;rotation:90} padding:12;implicitWidth:root.theme.buttonHeight;Accessible.name:"Previous month";onClicked:root.moveMonth(-1)}
 PanelButton{objectName:"calendarNextMonth";contentItem:AuroraIcon {iconName:"bar-chevron-down";colored:false;rotation:-90} padding:12;implicitWidth:root.theme.buttonHeight;Accessible.name:"Next month";onClicked:root.moveMonth(1)}
 }
 GridLayout {
 Layout.fillWidth:true;columns:7;uniformCellWidths:true;columnSpacing:3;rowSpacing:5
 Repeater{model:["Mon","Tue","Wed","Thu","Fri","Sat","Sun"];Text{required property string modelData;Layout.fillWidth:true;text:modelData;horizontalAlignment:Text.AlignHCenter;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail;Layout.preferredHeight:28}}
 Repeater {
 id:days;model:42
 Button {
 id:day;required property int index
 readonly property date dayDate:root.cellDate(index)
 readonly property bool chosen:root.sameDay(dayDate,root.selected)
 readonly property bool currentDay:root.sameDay(dayDate,root.today)
 objectName:"calendarDay-"+index
 Layout.fillWidth:true;Layout.preferredHeight:44;focusPolicy:Qt.StrongFocus;hoverEnabled:true
 Accessible.name:Qt.formatDateTime(dayDate,"dddd, d MMMM yyyy")+(currentDay?", today":"")
 Accessible.selected:chosen
 onClicked:root.select(dayDate,false)
 Keys.onReturnPressed:clicked()
 Keys.onEnterPressed:clicked()
 Keys.onLeftPressed:root.shift(-1)
 Keys.onRightPressed:root.shift(1)
 Keys.onUpPressed:root.shift(-7)
 Keys.onDownPressed:root.shift(7)
 Keys.onPressed:event=>{if(event.key===Qt.Key_Home){root.select(root.today,true);event.accepted=true;}}
 contentItem:Item {
 Text{anchors.centerIn:parent;text:day.dayDate.getDate();font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody;font.weight:day.chosen||day.currentDay?Font.DemiBold:Font.Normal;color:day.chosen?root.theme.onAccent:day.currentDay?root.calendarColor:day.dayDate.getMonth()!==root.month.getMonth()?root.theme.subtext1:root.theme.text}
 Row {
     anchors.horizontalCenter:parent.horizontalCenter; anchors.bottom:parent.bottom; spacing:3
     Repeater {
         model:root.eventsOn(day.dayDate).slice(0,3)
         Rectangle { required property var modelData; width:5;height:5;radius:3;color:day.chosen?root.theme.onAccent:root.eventColor(modelData) }
     }
 }
 }
 background:Item { Rectangle {anchors.centerIn:parent;width:Math.min(parent.width,parent.height);height:width;radius:width/2;color:day.chosen?root.theme.blue:day.hovered?root.theme.surface1:"transparent";border.width:day.visualFocus?2:day.currentDay&&!day.chosen?1:0;border.color:day.visualFocus?root.theme.focusRing:Qt.alpha(root.calendarColor,0.6);Behavior on color{ColorAnimation{duration:UiPreferences.reducedMotion?0:root.theme.motionFast}}} }
 }
 }
 }
 Item{Layout.fillHeight:true}
 RowLayout {
 Layout.fillWidth:true;spacing:root.theme.spaceSmall
 Text{Layout.fillWidth:true;text:CalendarService.localError || "Saved on this device";color:root.theme.subtext0;wrapMode:Text.WordWrap;font.pixelSize:13}
 PanelButton{objectName:"calendarSettings";label:root.settingsOpen?"Done":"Settings";quiet:true;onClicked:root.settingsOpen=!root.settingsOpen}
 }
 }
 ScrollView {
     visible:root.editing; Layout.fillWidth:true;Layout.fillHeight:true;clip:true;contentWidth:availableWidth
     EventEditor {
         id:editor
         width:parent.width
         onFinished: day => {
             root.editing=false
             root.detail=null
             CalendarService.localError=""
             if(day)root.select(new Date(day+"T12:00:00"),false)
         }
     }
 }
 ColumnLayout {
     visible:root.settingsOpen;Layout.fillWidth:true;Layout.fillHeight:true;spacing:14
     Text {text:"Calendar settings";color:root.theme.text;font.pixelSize:20;font.bold:true}
     Text {text:"Local calendars";color:root.theme.subtext0;font.pixelSize:14}
     Repeater {
         model:["Personal","Work","Study"]
         RowLayout {
             required property string modelData
             Rectangle {width:10;height:10;radius:5;color:root.eventColor({localId:true,calendar:parent.modelData})}
             Text {text:parent.modelData;color:root.theme.text;font.pixelSize:15}
         }
     }
     RowLayout {
         PanelButton {label:"Import .ics";onClicked:{Quickshell.execDetached(["python3",CalendarService.folder+"exchange.py","import"]);root.close()}}
         PanelButton {label:"Export .ics";onClicked:{Quickshell.execDetached(["python3",CalendarService.folder+"exchange.py","export"]);root.close()}}
     }
     Text {text:"Google Calendar · read only";color:root.theme.text;font.pixelSize:16;font.bold:true}
     Text {Layout.fillWidth:true;wrapMode:Text.WordWrap;text:CalendarService.busy?"Refreshing…":CalendarService.status;color:root.theme.subtext0}
     RowLayout {
         PanelButton {label:"Manage Google";onClicked:{Quickshell.execDetached(["python3",CalendarService.folder+"gcal.py","--manage"]);root.close()}}
         PanelButton {label:"Refresh";enabled:!CalendarService.busy;onClicked:CalendarService.refresh(true)}
     }
     Item {Layout.fillHeight:true}
 }
 Rectangle {
 visible:!root.editing&&!root.settingsOpen
 Layout.fillWidth:true;Layout.minimumWidth:0;Layout.fillHeight:true
 radius: root.theme.radiusCard
 color: root.theme.cardHighlight
 border.width: 1
 border.color: root.theme.cardOutline
 ColumnLayout {
 anchors.fill:parent;anchors.margins:root.theme.spaceMedium;spacing:root.theme.spaceMedium
 RowLayout {
 Layout.fillWidth:true
 Text{Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.WordWrap;text:root.detail?"Event details":Qt.formatDateTime(root.selected,"dddd, d MMMM");color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeSection;font.weight:Font.DemiBold}
 Rectangle{visible:!root.detail;implicitWidth:eventCount.implicitWidth+16;implicitHeight:28;radius:8;color:root.theme.iconWell
 Text{id:eventCount;anchors.centerIn:parent;text:root.selectedEvents.length+" event"+(root.selectedEvents.length===1?"":"s");color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail}
 }
 PanelButton{visible:!!root.detail&&!!root.detail.localId;label:"Edit";onClicked:root.edit(root.detail)}
 PanelButton{objectName:"calendarEventBack";visible:!!root.detail;label:"Back";onClicked:root.detail=null}
 }
 ListView {
 id:agenda;onCountChanged:root.focusAgenda();Layout.fillWidth:true;Layout.fillHeight:true;visible:!root.detail;clip:true;spacing:root.theme.spaceSmall;model:root.selectedEvents
 ScrollBar.vertical:MenuScrollBar{}
 delegate:Button {
 id:eventCard;readonly property string eventState:DayAgenda.state(modelData,root.today.getTime());objectName:"calendarEvent";required property var modelData;width:Math.max(0,agenda.width-10);height:details.implicitHeight+24;hoverEnabled:true;focusPolicy:Qt.StrongFocus
 onClicked:root.detail=modelData
 Keys.onReturnPressed:clicked()
 Keys.onEnterPressed:clicked()
 contentItem:Column {
 id:details;spacing:6
 Text{width:parent.width;text:eventCard.modelData.summary||"Event";textFormat:Text.PlainText;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody;font.weight:Font.DemiBold}
 Text{width:parent.width;text:eventCard.modelData.allDay?"All day":root.timeLabel(eventCard.modelData)+" · "+eventCard.eventState;wrapMode:Text.WordWrap;color:root.eventColor(eventCard.modelData);font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
 Text{width:parent.width;visible:text.length>0;text:eventCard.modelData.location||eventCard.modelData.calendar||"";textFormat:Text.PlainText;elide:Text.ElideRight;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
 }
 padding:12
 Accessible.name:(modelData.summary||"Event")+", "+root.timeLabel(modelData)
 background:Rectangle{radius:root.theme.radiusCard;color:eventCard.hovered?root.theme.surface1:eventCard.eventState==="Now"?Qt.alpha(root.calendarColor,0.10):root.theme.surface0;border.width:eventCard.visualFocus?2:1;border.color:eventCard.visualFocus?root.theme.focusRing:eventCard.hovered?root.theme.controlOutline:root.theme.outline;Behavior on color{ColorAnimation{duration:UiPreferences.reducedMotion?0:root.theme.motionFast}}}
 }
 MenuEmptyState {
     parent: agenda
     anchors.fill: parent
     visible: root.selectedEvents.length === 0
     iconName: "calendar"
     title: CalendarService.loaded ? "No events scheduled" : "Loading events…"
     detail: CalendarService.loaded ? "Choose another day or add an event." : ""
 }
 }
 ScrollView {
 id:detailScroll;Layout.fillWidth:true;Layout.fillHeight:true;visible:!!root.detail;contentWidth:availableWidth;clip:true;ScrollBar.vertical:MenuScrollBar{}
 ColumnLayout {
 width:detailScroll.availableWidth;spacing:16
 Text{Layout.fillWidth:true;text:root.detail?root.detail.summary:"";textFormat:Text.PlainText;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(22);font.weight:Font.DemiBold}
 Text{Layout.fillWidth:true;text:root.detail?Qt.formatDateTime(new Date(root.detail.start),"dddd, d MMMM yyyy")+"\n"+root.timeLabel(root.detail):"";color:root.calendarColor;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight}
 Text{Layout.fillWidth:true;text:root.detail?[root.detail.calendar,root.detail.location].filter(v=>!!v).join("\n"):"";textFormat:Text.PlainText;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody}
 Text{Layout.fillWidth:true;text:root.detail?(root.detail.localId ? root.detail.repeat==="Never"?"Local event":"Repeats "+root.detail.repeat.toLowerCase() : root.detail.description||"Read-only calendar"):"";textFormat:Text.PlainText;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody}
 }
 }
 }
 }
}
}
