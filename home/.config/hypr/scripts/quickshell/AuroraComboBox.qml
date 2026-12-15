import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
ComboBox {
    id: control
    MenuTheme {id: theme}
    wheelEnabled:false
    hoverEnabled:true
    focusPolicy:Qt.StrongFocus
    opacity:enabled?1:theme.disabledOpacity
    implicitHeight:theme.buttonHeight
    leftPadding:14;rightPadding:36
    font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:theme.buttonTextSize
    contentItem:Text {text:control.displayText;font:control.font;color:control.enabled?theme.text:theme.subtext1;elide:Text.ElideRight;verticalAlignment:Text.AlignVCenter}
    indicator:AuroraIcon {x:control.width-width-12;y:(control.height-height)/2;width:16;height:16;iconName:"bar-chevron-down";colored:false;rotation:control.popup.visible?180:0;opacity:control.enabled?0.85:0.6
        Behavior on rotation { NumberAnimation { duration: theme.motionFast; easing.type: Easing.OutCubic } }
    }

    background:Rectangle {radius:theme.radiusControl;color:theme.controlSurface(control.down,control.hovered,control.popup.visible,false);border.width:control.visualFocus?2:1;border.color:control.visualFocus?theme.focusRing:control.popup.visible?Qt.alpha(theme.blue,0.30):control.hovered?theme.hoverOutline:theme.controlOutline;Behavior on color {ColorAnimation {duration:theme.motionFast}}}
    delegate:ItemDelegate {
        id:option;required property int index;required property var modelData
        readonly property bool chosen:control.currentIndex===index
        width:ListView.view?ListView.view.width:control.width-12
        implicitHeight:Math.max(theme.buttonHeight,optionLabel.implicitHeight+20)
        padding:theme.spaceSmall;horizontalPadding:theme.spaceRow;highlighted:control.highlightedIndex===index;hoverEnabled:true
        Accessible.name:optionLabel.text;Accessible.selected:chosen
        contentItem:RowLayout {spacing:theme.spaceRow
            Text {id:optionLabel;Layout.fillWidth:true;Layout.minimumWidth:0;wrapMode:Text.Wrap;textFormat:Text.PlainText;text:control.textRole?modelData[control.textRole]:modelData;color:theme.text;font:control.font;verticalAlignment:Text.AlignVCenter}
            Text {Layout.preferredWidth:18;Layout.alignment:Qt.AlignVCenter;text:option.chosen?"✓":"";color:theme.sapphire;font.family:UiPreferences.fontFamily;font.pixelSize:theme.typeBody;font.weight:Font.DemiBold}
        }
        background:Rectangle {radius:theme.radiusControl;color:theme.controlSurface(option.down,option.hovered,option.highlighted,true);border.width:option.highlighted&&UiPreferences.highContrast?1:0;border.color:Qt.alpha(theme.blue,0.28)
            Behavior on color { ColorAnimation { duration: theme.motionFast; easing.type: Easing.OutQuad } }
        }
    }

    popup:Popup {
        y:control.height+6;width:control.width;padding:6
        enter:Transition {NumberAnimation {property:"opacity";from:0;to:1;duration:theme.motionFast;easing.type:Easing.OutCubic}}
        exit:Transition {NumberAnimation {property:"opacity";from:1;to:0;duration:theme.motionExit;easing.type:Easing.InQuad}}
        implicitHeight:Math.min(contentItem.implicitHeight+12,440)
        background:Rectangle {radius:theme.radiusCard;color:theme.panelHighlight;border.width:1;border.color:theme.panelOutline}
        contentItem:ListView {spacing:2;clip:true;implicitHeight:contentHeight;model:control.popup.visible?control.delegateModel:null;currentIndex:control.highlightedIndex;ScrollBar.vertical:MenuScrollBar {}}
    }
}
