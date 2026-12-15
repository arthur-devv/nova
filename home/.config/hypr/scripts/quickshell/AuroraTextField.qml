import QtQuick
import QtQuick.Controls
TextField {
    id: control
    readonly property alias contextMenu:editMenu
    property bool clearButtonEnabled:false
    MenuTheme { id: palette }
    implicitHeight: palette.buttonHeight; implicitWidth: 200
    leftPadding: 14; rightPadding: clearSearch.visible ? 48 : 12
    font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing; font.pixelSize: palette.buttonTextSize
    color: enabled ? palette.text : palette.subtext1
    placeholderTextColor: palette.subtext1
    selectionColor: Qt.alpha(palette.blue,0.35); selectedTextColor: palette.text
    selectByMouse: true; hoverEnabled: true
    function openEditMenu(x,y) {forceActiveFocus();editMenu.popup(control,x,y);}
    Keys.onPressed:event=>{
        if(event.key===Qt.Key_Menu||(event.key===Qt.Key_F10&&(event.modifiers&Qt.ShiftModifier))){openEditMenu(12,height);event.accepted=true;}
    }
    MouseArea {
        objectName:"textContextTarget"
        anchors.fill:parent
        acceptedButtons:Qt.RightButton
        onClicked:mouse=>control.openEditMenu(mouse.x,mouse.y)
    }
    ToolButton {
        id:clearSearch;objectName:"clearSearch";width:40;height:Math.min(40,control.height-8)
        x:control.width-width-4;y:(control.height-height)/2
        visible:control.clearButtonEnabled&&control.length>0&&!control.readOnly&&control.echoMode===TextInput.Normal
        enabled:control.enabled;hoverEnabled:true;focusPolicy:Qt.StrongFocus;padding:11
        Accessible.name:"Clear search";Accessible.description:"Clear the text and return to search"
        onClicked:{control.clear();control.forceActiveFocus();}
        Keys.onReturnPressed:clicked()
        Keys.onEnterPressed:clicked()
        background:Rectangle {radius:palette.radiusControl;color:clearSearch.down?palette.surface2:clearSearch.hovered?palette.surface0:"transparent";border.width:clearSearch.visualFocus?2:0;border.color:palette.focusRing}
        contentItem:AuroraIcon {iconName:"close";colored:false;width:18;height:18}
        AuroraToolTip {visible:clearSearch.hovered;text:"Clear search"}
    }
    AuroraMenu {
        id:editMenu
        onClosed:if(control.enabled)control.forceActiveFocus()
        AuroraMenuItem {objectName:"editUndo";text:"Undo";keyHint:"Ctrl+Z";enabled:!control.readOnly&&control.canUndo;onTriggered:control.undo()}
        AuroraMenuItem {objectName:"editRedo";text:"Redo";keyHint:"Ctrl+Shift+Z";enabled:!control.readOnly&&control.canRedo;onTriggered:control.redo()}
        MenuSeparator {contentItem:Rectangle {implicitHeight:1;color:palette.outline}}
        AuroraMenuItem {objectName:"editCut";text:"Cut";keyHint:"Ctrl+X";enabled:!control.readOnly&&control.echoMode===TextInput.Normal&&control.selectedText.length>0;onTriggered:control.cut()}
        AuroraMenuItem {objectName:"editCopy";text:"Copy";keyHint:"Ctrl+C";enabled:control.echoMode===TextInput.Normal&&control.selectedText.length>0;onTriggered:control.copy()}
        AuroraMenuItem {objectName:"editPaste";text:"Paste";keyHint:"Ctrl+V";enabled:!control.readOnly&&control.canPaste;onTriggered:control.paste()}
        MenuSeparator {contentItem:Rectangle {implicitHeight:1;color:palette.outline}}
        AuroraMenuItem {objectName:"editSelectAll";text:"Select all";keyHint:"Ctrl+A";enabled:control.length>0;onTriggered:control.selectAll()}
    }
    background: Rectangle {
        radius: palette.radiusControl; color: control.activeFocus ? palette.surface0 : control.hovered ? palette.surface0 : palette.mantle
        border.width: control.activeFocus ? 2 : 1
        border.color: control.activeFocus ? palette.focusRing : control.hovered ? palette.hoverOutline : palette.controlOutline
        Behavior on color { ColorAnimation { duration: palette.motionFast; easing.type: Easing.OutQuad } }
        Behavior on border.color {ColorAnimation {duration:UiPreferences.reducedMotion?0:palette.motionFast}}
    }
}
