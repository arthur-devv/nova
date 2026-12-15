import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQml.Models
import Quickshell
import Quickshell.Services.SystemTray
import "../"
Panel {
    id:root
    property string activeMode:""     // position in the tray when the panel opens
    // Keep the item itself: positions change when other apps come and go.
    property SystemTrayItem trayItem:null
    property var trail:[]
    onActiveModeChanged:{trail=[];trayItem=activeMode===""?null:SystemTray.items.values[Number(activeMode)] || null}
    onVisibleChanged:if(!visible)trail=[]
    readonly property var currentHandle:trail.length?trail[trail.length-1]:trayItem?trayItem.menu:null
    readonly property int entryCount:entries.count
    title:trayItem?(trayItem.title||"Application menu"):"Application menu"
    headerIcon:"launcher"
    accentColor:theme.blue
    showBack:false
    function activateEntry(entry){if(!entry||entry.isSeparator||!entry.enabled)return;if(entry.hasChildren)trail=trail.concat([entry]);else {entry.triggered();close()}}
    // Retain each ancestor opener so submenu entries stay alive during navigation.
    QsMenuOpener {id:rootOpener;menu:root.trayItem?root.trayItem.menu:null}
    Instantiator {model:root.trail;delegate:QsMenuOpener {required property var modelData;menu:modelData}}
    QsMenuOpener {id:opener;menu:root.currentHandle;onChildrenChanged:Qt.callLater(()=>{entries.currentIndex=-1;entries.moveSelection(1);entries.forceActiveFocus()})}
    ColumnLayout {
        anchors.fill:parent;spacing:8
        PanelButton {visible:root.trail.length>0;label:"‹ Back to previous menu";quiet:true;onClicked:root.trail=root.trail.slice(0,-1)}
        ListView {
            id:entries;objectName:"auroraTrayEntries"
            Layout.fillWidth:true;Layout.fillHeight:true;model:opener.children
            clip:true;spacing:4;focus:true;currentIndex:0
            ScrollBar.vertical:MenuScrollBar {}
            function moveSelection(delta){for(let n=0;n<count;n++){let i=(currentIndex+delta+count)%count;currentIndex=i;let e=model.values[i];if(e&&!e.isSeparator&&e.enabled){positionViewAtIndex(i,ListView.Contain);break}}}
            function invokeCurrent(){root.activateEntry(model.values[currentIndex])}
            Keys.onDownPressed:moveSelection(1)
            Keys.onUpPressed:moveSelection(-1)
            Keys.onReturnPressed:invokeCurrent()
            Keys.onEnterPressed:invokeCurrent()
            Keys.onRightPressed:if(currentItem && currentItem.modelData.hasChildren)invokeCurrent()
            Keys.onLeftPressed:if(root.trail.length)root.trail=root.trail.slice(0,-1)
            delegate:Button {
                id:entry;required property var modelData;required property int index
                width:ListView.view.width;height:modelData.isSeparator?12:Math.max(root.theme.buttonHeight,entryLabel.implicitHeight+24)
                enabled:!modelData.isSeparator&&modelData.enabled
                padding:12;hoverEnabled:true
                onHoveredChanged:if(hovered)entries.currentIndex=index
                Accessible.name:modelData.isSeparator?"":modelData.text
                background:Rectangle {radius:root.theme.radiusControl;color:entry.down?root.theme.surface1:entry.hovered||entry.visualFocus||entries.currentIndex===entry.index?root.theme.selection:"transparent";Rectangle {visible:entry.modelData.isSeparator;x:8;y:6;width:parent.width-16;height:1;color:root.theme.outline}}
                contentItem:RowLayout {
                    spacing:10
                    Text {font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;visible:entry.modelData.checkState===Qt.Checked;text:"✓";font.pixelSize:UiPreferences.fontSize(16);color:root.theme.blue}
                    Image {visible:!entry.modelData.isSeparator&&!!entry.modelData.icon;Layout.preferredWidth:20;Layout.preferredHeight:20;source:entry.modelData.isSeparator?"":entry.modelData.icon;sourceSize:Qt.size(20,20)}
                    Text {id:entryLabel;Layout.fillWidth:true;text:entry.modelData.isSeparator?"":entry.modelData.text.replace(/&&/g,"\u0001").replace(/&/g,"").replace(/\u0001/g,"&");textFormat:Text.PlainText;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(14);color:entry.enabled?root.theme.text:root.theme.subtext1;wrapMode:Text.WordWrap}
                    Text {font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;visible:!entry.modelData.isSeparator&&entry.modelData.hasChildren;text:"›";font.pixelSize:UiPreferences.fontSize(20);color:root.theme.subtext0}
                }
                onClicked:root.activateEntry(modelData)
            }
        }
        Text {font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;visible:!root.trayItem||root.entryCount===0;Layout.fillWidth:true;text:root.trayItem?"Loading application menu…":"This application menu is unavailable.";color:root.theme.subtext0;font.pixelSize:UiPreferences.fontSize(14);wrapMode:Text.WordWrap}
    }
}
