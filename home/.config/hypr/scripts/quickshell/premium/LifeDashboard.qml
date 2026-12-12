import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../"
import "../calendar/DayAgenda.js" as DayAgenda
Panel {
    id:root
 readonly property color calendarColor:theme.blue;headerIcon:"calendar";accentColor:calendarColor
    title:"Your day"
    subtitle:Qt.formatDateTime(now,"dddd, d MMMM yyyy")
    showBack:false
    property date now:new Date()
    property date selected:new Date()
    property date month:new Date(selected.getFullYear(),selected.getMonth(),1)
    property var detail:null
    readonly property bool isToday:sameDay(selected,now)
    readonly property var events:DayAgenda.ordered(CalendarService.events.filter(e=>new Date(e.start)<new Date(selected.getFullYear(),selected.getMonth(),selected.getDate()+1)&&new Date(e.end)>new Date(selected.getFullYear(),selected.getMonth(),selected.getDate())))
    readonly property var overview:DayAgenda.overview(events,now.getTime())
    function sameDay(a,b){return a.toDateString()===b.toDateString();}
    function cellDate(i){let offset=(month.getDay()+6)%7;return new Date(month.getFullYear(),month.getMonth(),1-offset+i);}
    function choose(d,focusDay){selected=d;month=new Date(d.getFullYear(),d.getMonth(),1);detail=null;if(focusDay)Qt.callLater(()=>{for(let i=0;i<42;i++){let item=days.itemAt(i);if(item&&sameDay(item.dayDate,d)){item.forceActiveFocus();break;}}});}
    function shift(n){choose(new Date(selected.getFullYear(),selected.getMonth(),selected.getDate()+n),true);}
    function focusAgenda(){agendaPosition.restart();}
    Timer {id:agendaPosition;interval:120;onTriggered:{if(root.isToday&&agenda.count>0){agenda.forceLayout();agenda.currentIndex=DayAgenda.focusIndex(root.events,root.now.getTime());agenda.positionViewAtIndex(agenda.currentIndex,ListView.Beginning);Qt.callLater(()=>{for(let i=0;i<=agenda.currentIndex;i++){let row=agenda.itemAtIndex(i);if(row&&row.y<=agenda.contentY&&row.y+row.height>agenda.contentY){agenda.contentY=Math.max(0,row.y);break;}}});}else agenda.positionViewAtBeginning();}}
    function timeLabel(e){if(e.allDay)return "All day";return Qt.formatDateTime(new Date(e.start),sameDay(new Date(e.start),new Date(e.end))?"HH:mm":"d MMM HH:mm")+" – "+Qt.formatDateTime(new Date(e.end),sameDay(new Date(e.start),new Date(e.end))?"HH:mm":"d MMM HH:mm");}
    function openDay(){Quickshell.execDetached(["xdg-open","https://calendar.google.com/calendar/u/0/r/day/"+selected.getFullYear()+"/"+(selected.getMonth()+1)+"/"+selected.getDate()]);}
    onEventsChanged:focusAgenda()
    onSelectedChanged:focusAgenda()
    Component.onCompleted:{CalendarService.refresh(false);focusAgenda();}
    Timer {interval:1000;running:root.visible;repeat:true;onTriggered:root.now=new Date()}
    ColumnLayout {
        anchors.fill:parent;spacing:20
        RowLayout {
            Layout.fillWidth:true;Layout.preferredHeight:80;spacing:20
            ColumnLayout {Layout.preferredWidth:300;spacing:4
                Text {text:Qt.formatDateTime(root.now,"HH:mm");color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:44;font.weight:Font.Light}
                Text {text:root.isToday?"Today":Qt.formatDateTime(root.selected,"dddd, d MMMM");color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(15)}
            }
            Rectangle {Layout.preferredWidth:1;Layout.preferredHeight:64;color:root.theme.outline}
            ColumnLayout {Layout.fillWidth:true;spacing:8
                SectionLabel {text:root.isToday?"Now":"Selected day"}
                Text {Layout.fillWidth:true;text:!CalendarService.loaded?"Loading calendar…":!root.isToday?Qt.formatDateTime(root.selected,"d MMMM"):root.overview.current.length?(root.overview.current[0].summary||"Event"):"No event right now";textFormat:Text.PlainText;color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(20);font.weight:Font.Medium;elide:Text.ElideRight}
                Text {Layout.fillWidth:true;text:root.isToday&&root.overview.current.length?root.timeLabel(root.overview.current[0])+(root.overview.current.length>1?" · "+(root.overview.current.length-1)+" overlapping":""):root.events.length+(root.events.length===1?" event":" events");color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(13);elide:Text.ElideRight}
            }
            ColumnLayout {Layout.fillWidth:true;spacing:8
                SectionLabel {text:"Next"}
                Text {Layout.fillWidth:true;text:root.overview.next?root.overview.next.summary||"Event":"No later appointments";textFormat:Text.PlainText;color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(20);font.weight:Font.Medium;elide:Text.ElideRight}
                Text {Layout.fillWidth:true;text:root.overview.next?root.timeLabel(root.overview.next):root.isToday?"For the rest of today":"On this day";color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(13);elide:Text.ElideRight}
            }
        }
        Rectangle {Layout.fillWidth:true;Layout.preferredHeight:1;color:root.theme.outline}
        RowLayout {
            Layout.fillWidth:true;Layout.fillHeight:true;spacing:28
            ColumnLayout {
                Layout.preferredWidth:300;Layout.minimumWidth:300;Layout.maximumWidth:300;Layout.fillHeight:true;spacing:8
                RowLayout {Layout.fillWidth:true
                    Text {Layout.fillWidth:true;text:Qt.formatDateTime(root.month,"MMMM yyyy");color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(17);font.weight:Font.DemiBold}
                    PanelButton {label:"‹";quiet:true;implicitWidth:40;Accessible.name:"Previous month";onClicked:root.choose(new Date(root.month.getFullYear(),root.month.getMonth()-1,1),true)}
                    PanelButton {label:"›";quiet:true;implicitWidth:40;Accessible.name:"Next month";onClicked:root.choose(new Date(root.month.getFullYear(),root.month.getMonth()+1,1),true)}
                }
                GridLayout {
                    Layout.fillWidth:true;columns:7;uniformCellWidths:true;columnSpacing:2;rowSpacing:4
                    Repeater {model:["Mon","Tue","Wed","Thu","Fri","Sat","Sun"];Text {required property string modelData;Layout.fillWidth:true;Layout.preferredHeight:24;text:modelData;horizontalAlignment:Text.AlignHCenter;color:root.theme.subtext1;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(13)}}
                    Repeater {id:days;model:42
                        Button {
                            id:day;required property int index;objectName:"calendarDay-"+index;readonly property date dayDate:root.cellDate(index);readonly property bool chosen:root.sameDay(dayDate,root.selected)
                            readonly property bool hasEvents:CalendarService.events.some(e=>new Date(e.start)<new Date(dayDate.getFullYear(),dayDate.getMonth(),dayDate.getDate()+1)&&new Date(e.end)>new Date(dayDate.getFullYear(),dayDate.getMonth(),dayDate.getDate()))
                            Layout.fillWidth:true;Layout.preferredHeight:40;hoverEnabled:true;focusPolicy:Qt.StrongFocus;Accessible.name:Qt.formatDateTime(dayDate,"dddd, d MMMM yyyy")
                            onClicked:root.choose(dayDate,false)
                            Keys.onReturnPressed:clicked()
                            Keys.onLeftPressed:root.shift(-1)
                            Keys.onRightPressed:root.shift(1)
                            Keys.onUpPressed:root.shift(-7)
                            Keys.onDownPressed:root.shift(7)
                            Keys.onPressed:event=>{if(event.key===Qt.Key_Home){root.choose(root.now,true);event.accepted=true;}}
                            background:Rectangle {radius:root.theme.radiusControl;color:day.chosen?root.calendarColor:day.hovered?root.theme.surface0:"transparent";border.width:day.visualFocus||root.sameDay(day.dayDate,root.now)?1:0;border.color:root.calendarColor}
                            contentItem:Item {Text {anchors.centerIn:parent;text:day.dayDate.getDate();color:day.chosen?root.theme.crust:day.dayDate.getMonth()===root.month.getMonth()?root.theme.text:root.theme.subtext1;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(14)}
                                Rectangle {visible:day.hasEvents;anchors.horizontalCenter:parent.horizontalCenter;anchors.bottom:parent.bottom;anchors.bottomMargin:1;width:3;height:3;radius:2;color:day.chosen?root.theme.crust:root.calendarColor}
                            }
                        }
                    }
                }
                PanelButton {Layout.fillWidth:true;label:"Back to today";quiet:true;onClicked:root.choose(new Date(),true)}
                Rectangle {Layout.fillWidth:true;Layout.preferredHeight:1;color:root.theme.outline}
                Item {Layout.fillHeight:true;Layout.minimumHeight:0}
                Text {Layout.fillWidth:true;text:CalendarService.busy?"Updating calendar…":CalendarService.status;textFormat:Text.PlainText;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(13)}
                Text {Layout.fillWidth:true;visible:CalendarService.lastSuccess>0;text:CalendarService.lastSuccess?"Updated "+Qt.formatDateTime(new Date(CalendarService.lastSuccess),"d MMM, HH:mm"):"";color:root.theme.subtext1;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(13)}
                RowLayout {Layout.fillWidth:true
                    PanelButton {label:"Refresh";quiet:true;enabled:!CalendarService.busy;onClicked:CalendarService.refresh(true)}
                    PanelButton {Layout.fillWidth:true;label:"Calendar settings";quiet:true;onClicked:root.open("settings","calendar")}
                }
            }
            Rectangle {Layout.preferredWidth:1;Layout.fillHeight:true;color:root.theme.outline}
            ColumnLayout {
                Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumWidth:0;spacing:16
                RowLayout {Layout.fillWidth:true
                    Text {Layout.fillWidth:true;text:root.detail?"Event details":Qt.formatDateTime(root.selected,"dddd, d MMMM");color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(20);font.weight:Font.DemiBold}
                    PanelButton {visible:!!root.detail;label:"Back";quiet:true;onClicked:root.detail=null}
                }
                ListView {
                    id:agenda;objectName:"dayAgenda";footer:Item {width:agenda.width;height:Math.max(0,agenda.height-100)}
Layout.fillWidth:true;Layout.fillHeight:true;visible:!root.detail;clip:true;model:root.events;spacing:4;onCountChanged:root.focusAgenda();ScrollBar.vertical:MenuScrollBar{}
                    delegate:Button {
                        id:eventRow;required property var modelData;readonly property string stateLabel:DayAgenda.state(modelData,root.now.getTime());width:agenda.width-12;implicitHeight:Math.max(80,rowBody.implicitHeight+24);hoverEnabled:true;padding:12;focusPolicy:Qt.StrongFocus
                        Accessible.name:(modelData.summary||"Event")+", "+root.timeLabel(modelData)+", "+stateLabel
                        onClicked:root.detail=modelData
                        Keys.onReturnPressed:clicked()
                        background:Rectangle {radius:root.theme.radiusControl;color:eventRow.stateLabel==="Now"?root.theme.selection:eventRow.hovered?root.theme.surface0:"transparent";border.width:eventRow.visualFocus?2:0;border.color:root.calendarColor}
                        contentItem:RowLayout {
                            id:rowBody;spacing:16
                            ColumnLayout {Layout.preferredWidth:78;Layout.alignment:Qt.AlignTop;spacing:6
                                Text {text:eventRow.modelData.allDay?"All day":Qt.formatDateTime(new Date(eventRow.modelData.start),"HH:mm");color:eventRow.stateLabel==="Now"?root.calendarColor:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(15);font.weight:Font.Medium}
                                Text {text:eventRow.stateLabel;color:root.theme.subtext1;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(13)}
                            }
                            Rectangle {Layout.preferredWidth:2;Layout.fillHeight:true;color:eventRow.stateLabel==="Now"?root.calendarColor:root.theme.outline;radius:1}
                            ColumnLayout {Layout.fillWidth:true;spacing:6
                                Text {Layout.fillWidth:true;text:eventRow.modelData.summary||"Event";textFormat:Text.PlainText;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(16);font.weight:Font.Medium}
                                Text {Layout.fillWidth:true;text:root.timeLabel(eventRow.modelData);color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(13);elide:Text.ElideRight}
                                Text {Layout.fillWidth:true;text:eventRow.modelData.location||eventRow.modelData.calendar||"";textFormat:Text.PlainText;color:root.theme.subtext1;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(13);elide:Text.ElideRight}
                            }
                        }
                    }
                    Text {visible:root.events.length===0;anchors.centerIn:parent;text:CalendarService.loaded?"No saved events for this day":"Loading events…";color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(15)}
                }
                ScrollView {
                    id:details;visible:!!root.detail;Layout.fillWidth:true;Layout.fillHeight:true;contentWidth:availableWidth;clip:true;ScrollBar.vertical:MenuScrollBar{}
                    ColumnLayout {width:details.availableWidth;spacing:20
                        Text {Layout.fillWidth:true;text:root.detail?root.detail.summary:"";textFormat:Text.PlainText;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(24);font.weight:Font.DemiBold}
                        Text {Layout.fillWidth:true;text:root.detail?root.timeLabel(root.detail):"";wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.calendarColor;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(15)}
                        Text {Layout.fillWidth:true;text:root.detail?[root.detail.calendar,root.detail.location].filter(x=>!!x).join("\n"):"";textFormat:Text.PlainText;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(14)}
                        Text {Layout.fillWidth:true;text:root.detail?root.detail.description||"No additional details":"";textFormat:Text.PlainText;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(15)}
                    }
                }
                RowLayout {Layout.fillWidth:true;spacing:8
                    PanelButton {label:"Upcoming events";quiet:true;onClicked:root.open("agenda")}
                    PanelButton {label:"Timer";quiet:true;onClicked:root.open("clock")}
                    Item {Layout.fillWidth:true}
                    PanelButton {label:"Google Calendar";quiet:true;onClicked:root.openDay()}
                }
            }
        }
    }
}
