import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import "../"
Panel {
    id:root
    property string activeMode:"1"
    property string selectedAddress:""
    title:"Workspace "+activeMode;subtitle:"";headerIcon:"displays";showBack:false
    function refresh() {WindowIndex.refresh();nameField.text=AuroraControl.workspaceName(activeMode);let w=Hyprland.activeToplevel;selectedAddress=w?(w.address.startsWith("0x")?w.address:"0x"+w.address):"";}
    Component.onCompleted:refresh()
    onActiveModeChanged:refresh()
    ColumnLayout {
        anchors.fill:parent;spacing:12
        Text {text:"Workspace name";font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(14);color:root.theme.subtext0}
        AuroraTextField {id:nameField;objectName:"workspaceName";Layout.fillWidth:true;maximumLength:24;placeholderText:"Main, Projects, Music…";onAccepted:save.clicked()}
        RowLayout {
            Layout.fillWidth:true
            PanelButton {id:save;objectName:"saveWorkspaceName";Layout.fillWidth:true;label:"Save name";accented:true;enabled:nameField.text.trim()!==AuroraControl.workspaceName(root.activeMode);onClicked:AuroraControl.run("workspace-name",[root.activeMode,nameField.text])}
            PanelButton {label:"Reset";enabled:nameField.text!=="";onClicked:{nameField.text="";AuroraControl.run("workspace-name",[root.activeMode,""]);}}
        }
        PanelButton {Layout.fillWidth:true;label:"Move current window here";enabled:root.selectedAddress!=="";onClicked:{AuroraControl.run("move-window",[root.activeMode,root.selectedAddress]);root.close();}}
        Text {text:"Open windows · "+WindowIndex.inWorkspace(root.activeMode).length;color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(15);font.weight:Font.DemiBold}
        ListView {
            Layout.fillWidth:true;Layout.fillHeight:true;clip:true;spacing:10;model:WindowIndex.inWorkspace(root.activeMode)
            ScrollBar.vertical:MenuScrollBar {}
            delegate:Button {
                id:windowRow
                required property var modelData
                readonly property var appEntry:DesktopEntries.heuristicLookup(modelData.app)
                width:ListView.view.width;height:82;padding:16;hoverEnabled:true;focusPolicy:Qt.StrongFocus
                Accessible.name:"Switch to "+modelData.title
                contentItem:RowLayout {
                    spacing:12
                    Rectangle {Layout.preferredWidth:32;Layout.preferredHeight:32;radius:7;color:Qt.alpha(root.theme.blue,0.12);Image {id:appIcon;anchors.centerIn:parent;width:24;height:24;source:windowRow.appEntry?Quickshell.iconPath(windowRow.appEntry.icon,true):"";sourceSize:Qt.size(48,48);fillMode:Image.PreserveAspectFit}
                        AuroraIcon {visible:appIcon.status!==Image.Ready;anchors.centerIn:parent;iconName:"displays";width:20;height:20}}
                    ColumnLayout {Layout.fillWidth:true;spacing:4
                        Text {Layout.fillWidth:true;text:windowRow.modelData.title;textFormat:Text.PlainText;elide:Text.ElideRight;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(14);font.weight:Font.Medium;color:root.theme.text}
                        Text {Layout.fillWidth:true;text:windowRow.modelData.app;textFormat:Text.PlainText;elide:Text.ElideRight;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(12);color:root.theme.subtext0}
                    }
                }
                background:Rectangle {radius:root.theme.radiusControl;color:windowRow.down?root.theme.surface2:windowRow.hovered?root.theme.surface1:root.theme.surface0;border.width:windowRow.visualFocus?2:1;border.color:windowRow.visualFocus?root.theme.blue:root.theme.outline}
                Keys.onReturnPressed:clicked()
                Keys.onEnterPressed:clicked()
                onClicked:{let address=modelData.address;root.close();Qt.callLater(()=>WindowIndex.focus(address));}
            }
            Text {anchors.centerIn:parent;visible:parent.count===0;text:"No open windows\nOpen an app or move a window here.";width:parent.width-24;wrapMode:Text.WordWrap;horizontalAlignment:Text.AlignHCenter;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(14)}
        }
        PanelNotice {Layout.fillWidth:true;visible:AuroraControl.error!=="";text:AuroraControl.error;error:true}
    }
}
