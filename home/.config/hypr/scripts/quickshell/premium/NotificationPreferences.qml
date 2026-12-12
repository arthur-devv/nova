import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../"
Panel {
    id:root
    title:"Notifications";headerIcon:"notifications";accentColor:theme.blue
    property var appNames:[]
    function rebuild() {let names=Object.keys(AuroraControl.preferences.appPopups);if(notifModel)for(let i=0;i<notifModel.count;i++){let n=notifModel.get(i).appName;if(!names.includes(n))names.push(n);}appNames=names.sort();}
    Component.onCompleted:rebuild()
    onNotifModelChanged:rebuild()
    Connections {target:root.notifModel || null;ignoreUnknownSignals:true;function onCountChanged(){root.rebuild();}}
    Connections {target:AuroraControl;function onPreferencesChanged(){root.rebuild();}}
    ScrollView {
        id:scroll;anchors.fill:parent;contentWidth:Math.max(0,availableWidth-12);clip:true
        ScrollBar.vertical:MenuScrollBar {}
        ColumnLayout {
            width:scroll.contentWidth;spacing:12
            PanelNotice {Layout.fillWidth:true;visible:AuroraControl.error!=="";text:AuroraControl.error;error:true}
            ControlCard {
                Layout.fillWidth:true;title:"Notification popups";iconName:"notifications"
                Text {Layout.fillWidth:true;text:AuroraControl.quietEnabled?"Managed by Do Not Disturb":AuroraControl.focusEnabled?"Managed by Focus":AuroraControl.dndEnabled?"Paused":"On";font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeBody;color:root.theme.subtext0}
                Flow {
                    Layout.fillWidth:true;spacing:6
                    PanelButton {label:"Pause 30 min";enabled:!AuroraControl.quietEnabled&&!AuroraControl.focusEnabled;onClicked:AuroraControl.silence("30")}
                    PanelButton {label:"Pause 1 hour";enabled:!AuroraControl.quietEnabled&&!AuroraControl.focusEnabled;onClicked:AuroraControl.silence("60")}
                    PanelButton {label:AuroraControl.dndEnabled?"Resume popups":"Pause indefinitely";enabled:!AuroraControl.quietEnabled&&!AuroraControl.focusEnabled;onClicked:AuroraControl.silence(AuroraControl.dndEnabled?"off":"on")}
                }
                Text {Layout.fillWidth:true;text:AuroraControl.preferences.silenceUntil>0?"Resume at "+Qt.formatDateTime(new Date(AuroraControl.preferences.silenceUntil),"HH:mm")+" · alerts stay in history":"Alerts stay in history while popups are paused.";wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail}
                PanelButton {label:"Do Not Disturb settings";quiet:true;onClicked:root.open("quietmode")}
            }
            ControlCard {
                Layout.fillWidth:true;title:"Notification history";iconName:"notifications"
                PanelCheckBox {Layout.fillWidth:true;text:"Keep history after a shell restart";checked:AuroraControl.preferences.persistHistory;onToggled:AuroraControl.run("notification-settings",[JSON.stringify({persistHistory:checked})])}
                Text {Layout.fillWidth:true;text:"Stored on this computer. Up to 200 alerts are kept.";wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail}
                RowLayout {
                    Layout.fillWidth:true
                    Text {Layout.fillWidth:true;text:"Keep for";color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeBody}
                    Repeater {model:[1,7,30];PanelButton {required property int modelData;label:modelData===1?"1 day":modelData+" days";selected:AuroraControl.preferences.retentionDays===modelData;onClicked:AuroraControl.run("notification-settings",[JSON.stringify({retentionDays:modelData})])}}
                }
                PanelButton {label:"Open history";quiet:true;onClicked:root.open("notifications")}
            }
            ControlCard {
                Layout.fillWidth:true;title:"Application popups";iconName:"launcher"
                Text {Layout.fillWidth:true;text:"Choose which apps can show popups. Their alerts still appear in history.";color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight}
                Repeater {model:root.appNames;PanelCheckBox {required property string modelData;Layout.fillWidth:true;text:modelData;checked:AuroraControl.appEnabled(modelData);onToggled:AuroraControl.run("app-popups",[modelData,checked?"on":"off"])}}
                Text {Layout.fillWidth:true;visible:root.appNames.length===0;text:"Apps appear after sending their first notification.";wrapMode:Text.WordWrap;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail}
            }
        }
    }
}
