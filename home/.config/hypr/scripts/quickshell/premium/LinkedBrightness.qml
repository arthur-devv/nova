import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../"
Rectangle {
    id:root
    MenuTheme {id:palette}
    property bool compact:false
    property bool slim:false
    property bool controlCentre:false
    property bool detailsExpanded:false
    readonly property int level: BrightnessService.level
    readonly property bool loaded: BrightnessService.loaded
    readonly property bool available: BrightnessService.available
    readonly property bool mixed: BrightnessService.mixed
    readonly property var monitors: BrightnessService.monitors
    readonly property string error: BrightnessService.error
    readonly property bool writing: BrightnessService.writing
    radius:palette.radiusCard;color:slim?"transparent":controlCentre&&!UiPreferences.highContrast?Qt.alpha(palette.surface0,0.70):palette.surface0;border.width:controlCentre&&!slim?1:0;border.color:palette.outline
    implicitHeight:content.implicitHeight+(slim?0:controlCentre?24:28)
    onVisibleChanged: {
        if (visible) BrightnessService.refresh()
        else detailsExpanded = false
    }
    Component.onCompleted: if (visible) BrightnessService.refresh()

    ColumnLayout {
        id:content;x:root.slim?0:root.controlCentre?12:14;y:x;width:parent.width-2*x;spacing:8
        RowLayout {
            visible:!root.slim;Layout.fillWidth:true;spacing:10
            Rectangle {visible:root.controlCentre;Layout.preferredWidth:32;Layout.preferredHeight:32;radius:palette.radiusControl;color:palette.iconWell;AuroraIcon {anchors.centerIn:parent;width:20;height:20;iconName:"displays";colored:UiPreferences.colorfulControls}}
            Text {Layout.fillWidth:true;text:root.controlCentre?"Displays":"Brightness · all displays";color:palette.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.controlCentre?palette.typeBody:UiPreferences.fontSize(14);font.weight:root.controlCentre?Font.Medium:Font.DemiBold}
            DisclosureButton {objectName:"controlDisplaysDetails";visible:root.controlCentre;section:"Displays";expanded:root.detailsExpanded;onClicked:root.detailsExpanded=!root.detailsExpanded}
            PanelButton {visible:!root.controlCentre;label:"Refresh";quiet:true;implicitHeight:40;enabled:!BrightnessService.busy;onClicked:BrightnessService.refresh(true)}
        }
        RowLayout {
            Layout.fillWidth:true;spacing:root.slim?10:5
            // Same 32 px slot and 20 px line icon as the Control Centre volume row.
            Item {visible:root.slim;Layout.preferredWidth:32;Layout.preferredHeight:32
                AuroraIcon {anchors.centerIn:parent;width:20;height:20;iconName:"brightness";colored:false;opacity:root.available?1:0.5}
                AuroraToolTip {visible:brightnessHover.hovered;text:"Brightness · all displays"}
                HoverHandler {id:brightnessHover}}
            AuroraSlider {
                id: slider
                objectName: "linkedBrightnessSlider"
                Layout.fillWidth: true
                implicitHeight: root.slim ? 28 : 48
                motionDuration: palette.motionFast
                accentColor: root.slim && UiPreferences.colorfulControls && !NovaColors.onyx ? palette.yellow : palette.blue
                wideTrack: root.slim
                from: 0
                to: 100
                stepSize: 1
                value: root.level
                enabled: root.available
                Accessible.name: "Brightness on all monitors"
                onMoved: BrightnessService.request(value)
                onPressedChanged: if (!pressed) BrightnessService.flush()
            }
            Text {
                visible: root.slim
                Layout.preferredWidth: 44
                horizontalAlignment: Text.AlignRight
                text: root.available ? root.level + "%" : "—"
                color: palette.subtext1
                font.features: { "tnum": 1 }
                font.family: UiPreferences.fontFamily
                font.pixelSize: UiPreferences.fontSize(12)
            }
            Text {visible:!root.slim;Layout.preferredWidth:42;horizontalAlignment:Text.AlignRight;text:root.loaded&&root.available?root.level+"%":"—";color:palette.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(14)}
        }
        Text {visible:!root.controlCentre&&(!root.compact||root.error!==""||!root.loaded);Layout.fillWidth:true;text:root.error || (!root.loaded?"Checking monitors…":BrightnessService.busy?(root.writing?"Updating all monitors…":"Checking monitors…"):root.controlCentre&&!root.available?"Brightness control unavailable":root.monitors.length+" displays · "+(root.mixed?"mixed brightness":"linked brightness"));color:root.error?palette.red:palette.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(12);wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight}
        Text {visible:root.controlCentre&&!root.detailsExpanded&&(root.error!==""||(root.loaded&&!root.available));Layout.fillWidth:true;text:root.error||"Brightness control unavailable";color:root.error?palette.red:palette.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:palette.typeDetail;wrapMode:Text.WordWrap}
        DisclosureContent {Layout.fillWidth:true;expanded:root.controlCentre&&root.detailsExpanded
        Text {visible:true;Layout.fillWidth:true;text:root.error || (!root.loaded?"Checking monitors…":BrightnessService.busy?(root.writing?"Updating all monitors…":"Checking monitors…"):root.controlCentre&&!root.available?"Brightness control unavailable":root.monitors.length+" displays · "+(root.mixed?"mixed brightness":"linked brightness"));color:root.error?palette.red:palette.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(12);wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight}
            PanelButton {objectName:"controlDisplaySettings";Layout.fillWidth:true;label:"Display settings";motionDuration:palette.motionFast;onClicked:DesktopNavigation.navigate("navigate","settings","displays")}
        }
    }
}
