import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../"
Button {
    id: control
    MenuTheme { id: palette }
    property string title: ""
    property string detail: ""
    property string iconName: "settings"
    property bool selected: false
    property bool grouped: false
    implicitHeight: grouped ? Math.max(42, labels.implicitHeight + 10) : Math.max(52, labels.implicitHeight + 18)
    implicitWidth: 260
    padding: grouped ? 6 : 12
    leftPadding: 12
    rightPadding: 12
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    opacity:enabled?1:palette.disabledOpacity
    Accessible.name: title + (detail ? ", " + detail : "")
    Keys.onReturnPressed: {if(enabled)clicked()}
    Keys.onEnterPressed: {if(enabled)clicked()}
    contentItem: RowLayout {
        spacing: palette.spaceRow
        AuroraIcon {
            Layout.preferredWidth: palette.iconNavigation
            Layout.preferredHeight: palette.iconNavigation
            iconName: control.iconName
            colored: control.grouped && UiPreferences.colorfulControls
        }
        ColumnLayout {
            id:labels;Layout.fillWidth: true;Layout.minimumWidth:0; spacing: palette.spaceUnit
            Text { Layout.fillWidth: true;Layout.minimumWidth:0; text: control.title; textFormat: Text.PlainText; color: palette.text; font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing; font.pixelSize: palette.typeBody; font.weight: control.selected ? Font.DemiBold : Font.Medium; wrapMode:Text.Wrap;lineHeight:UiPreferences.lineHeight }
            Text { visible: text.length > 0; Layout.fillWidth: true;Layout.minimumWidth:0; text: control.detail; textFormat: Text.PlainText; color: palette.subtext0; font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing; font.pixelSize: palette.typeDetail; wrapMode:Text.Wrap;lineHeight:UiPreferences.lineHeight }
        }
        AuroraIcon {iconName:"bar-chevron-down";colored:false;rotation:-90;Layout.preferredWidth:16;Layout.preferredHeight:16;opacity:control.selected||control.hovered||control.visualFocus?1:0.55
            Behavior on opacity { NumberAnimation { duration: palette.motionFast } }
        }
    }
    background: Rectangle {
        radius: palette.radiusControl
        color: palette.controlSurface(control.down,control.hovered,control.selected,control.grouped)
        border.width: control.visualFocus ? 2 : control.selected ? 1 : 0
        border.color: control.visualFocus ? palette.focusRing : Qt.alpha(palette.blue,0.25)
        Rectangle {visible:control.selected;anchors.left:parent.left;anchors.leftMargin:2;anchors.verticalCenter:parent.verticalCenter;width:3;height:20;radius:1.5;color:palette.blue}
        Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion?0:palette.motionFast}}
    }
}
