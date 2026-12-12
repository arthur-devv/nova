import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../"

Item {
    id: root
    implicitHeight: content.implicitHeight
    property bool busy: false
    property string error: ""
    property string pendingAction: ""
    readonly property var actions: [
        {action:"lock",label:"Lock",detail:"Secure this session",icon:"lock",tint:"#648db5",glyph:"󰌾"},
        {action:"suspend",label:"Sleep",detail:"Pause and resume later",icon:"sleep",tint:"#7862cf",glyph:"󰖔"},
        {action:"reboot",label:"Restart",detail:"Start a fresh session",icon:"restart",tint:"#ba8a52",glyph:"󰜉"},
        {action:"poweroff",label:"Shut Down",detail:"Turn off this computer",icon:"power",tint:"#ce636d",glyph:"󰐥"}
    ]
    readonly property var selectedAction: actions.find(a=>a.action===pendingAction) || actions[0]
    signal actionRequested(string action)
    MenuTheme {id:theme}
    function reset() { pendingAction=""; }
    function request(action) {
        if (busy || !actions.some(a=>a.action===action)) return;
        if (action==="lock") actionRequested(action);
        else {pendingAction=action;Qt.callLater(()=>cancelButton.forceActiveFocus());}
    }
    function confirm() {
        if (busy || !["suspend","reboot","poweroff"].includes(pendingAction)) return;
        const action=pendingAction;pendingAction="";actionRequested(action);
    }
    function cancel() {
        const action=pendingAction;pendingAction="";
        Qt.callLater(()=>{let b=tiles.itemAt(actions.findIndex(a=>a.action===action));if(b)b.forceActiveFocus();});
    }
    Keys.onEscapePressed:event=>{if(pendingAction!==""){cancel();event.accepted=true;}}
    ColumnLayout {
        id:content;width:parent.width;spacing:12
        GridLayout {
            objectName:"powerGrid";visible:root.pendingAction==="";Layout.fillWidth:true;columns:width<360?1:2;rowSpacing:12;columnSpacing:12
            Repeater {
                id:tiles;model:root.actions
                Button {
                    id:tile;required property var modelData
                    objectName:"power-"+modelData.action
                    Layout.fillWidth:true;Layout.preferredWidth:1
                    implicitHeight:Math.max(88,tileContent.implicitHeight+28)
                    padding:16;hoverEnabled:true;focusPolicy:Qt.StrongFocus;enabled:!root.busy
                    opacity:enabled?1:0.55
                    Accessible.name:modelData.label;Accessible.description:modelData.detail
                    Keys.onReturnPressed:event=>{if(enabled)clicked();event.accepted=true;}
                    Keys.onEnterPressed:event=>{if(enabled)clicked();event.accepted=true;}
                    onClicked:root.request(modelData.action)
                    background:Rectangle {
                        radius:14
                        color:tile.down?theme.surface1:tile.hovered?Qt.lighter(theme.surface0,1.10):Qt.alpha(theme.surface0,0.80)
                        border.width:tile.visualFocus?2:0
                        border.color:tile.visualFocus?theme.focusRing:tile.hovered?Qt.alpha(theme.text,0.22):theme.controlOutline
                        Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion?0:theme.motionFast}}
                    }
                    contentItem:RowLayout {
                        id:tileContent;spacing:14
                        Rectangle {
                            Layout.preferredWidth:42;Layout.preferredHeight:42;radius:21
                            color:tile.modelData.tint
                            Text {anchors.centerIn:parent;text:tile.modelData.glyph;font.family:"Iosevka Nerd Font";font.pixelSize:23;color:"white"}
                            Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion?0:theme.motionFast}}
                        }
                        ColumnLayout {Layout.fillWidth:true;spacing:5
                            Text {Layout.fillWidth:true;text:tile.modelData.label;textFormat:Text.PlainText;color:theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:theme.typeSection;font.weight:Font.DemiBold;wrapMode:Text.WordWrap}
                            Text {Layout.fillWidth:true;text:tile.modelData.detail;textFormat:Text.PlainText;color:theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:theme.typeDetail;wrapMode:Text.WordWrap;lineHeight:1.2}
                        }
                    }
                }
            }
        }
        Rectangle {
            objectName:"powerConfirmation";visible:root.pendingAction!=="";Layout.fillWidth:true
            implicitHeight:Math.max(228,confirmation.implicitHeight+40)
            radius:theme.radiusCard;color:Qt.alpha(theme.surface0,0.80);border.width:1;border.color:theme.controlOutline
            ColumnLayout {
                id:confirmation;x:20;y:20;width:parent.width-40;spacing:16
                RowLayout {Layout.fillWidth:true;spacing:14
                    Rectangle {Layout.preferredWidth:44;Layout.preferredHeight:44;radius:22;color:root.selectedAction.tint
                        Text {anchors.centerIn:parent;text:root.selectedAction.glyph;font.family:"Iosevka Nerd Font";font.pixelSize:23;color:"white"}}
                    Text {Layout.fillWidth:true;text:root.pendingAction==="suspend"?"Put this computer to sleep?":root.pendingAction==="reboot"?"Restart this computer?":"Shut down this computer?";color:theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:theme.typeSection;font.weight:Font.DemiBold;wrapMode:Text.WordWrap}
                }
                Text {Layout.fillWidth:true;text:root.pendingAction==="suspend"?"Your open apps will be waiting when you wake it.":"Save your work before continuing. Your open apps will close.";color:theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:theme.typeBody;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight}
                RowLayout {Layout.fillWidth:true;spacing:12
                    PanelButton {id:cancelButton;objectName:"powerCancel";Layout.fillWidth:true;label:"Cancel";enabled:!root.busy;onClicked:root.cancel()}
                    PanelButton {objectName:"powerConfirm";Layout.fillWidth:true;label:root.selectedAction.label;dangerous:root.pendingAction!=="suspend";accented:root.pendingAction==="suspend";enabled:!root.busy;onClicked:root.confirm()}
                }
            }
        }
        Text {objectName:"powerError";visible:root.error!=="";Layout.fillWidth:true;text:root.error;textFormat:Text.PlainText;color:theme.red;font.family:UiPreferences.fontFamily;font.pixelSize:theme.typeBody;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight}
    }
}
