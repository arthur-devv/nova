import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"
Rectangle {
    id:root
    MenuTheme {id:palette}
    property bool compact:false
    property bool slim:false
    property bool controlCentre:false
    property bool detailsExpanded:false
    property int level:0
    property int pending:-1
    property bool loaded:false
    property bool available:false
    property bool mixed:false
    property var monitors:[]
    property string error:""
    property bool writing:false
    radius:palette.radiusCard;color:slim?"transparent":controlCentre&&!UiPreferences.highContrast?Qt.alpha(palette.surface0,0.70):palette.surface0;border.width:controlCentre&&!slim?1:0;border.color:palette.outline
    implicitHeight:content.implicitHeight+(slim?0:controlCentre?24:28)
    function read() {if(!worker.running){writing=false;worker.command=["python3",Quickshell.env("HOME")+"/.config/hypr/scripts/desktop-settings.py","brightness-all"];worker.running=true;}}
    function commit() {
        if(pending<0 || worker.running)return;
        let value=pending;pending=-1;writing=true;worker.command=["python3",Quickshell.env("HOME")+"/.config/hypr/scripts/desktop-settings.py","brightness-all",String(value)];worker.running=true;
    }
    // DDC enumeration can hold the graphics driver's lock. Let the menu's
    // surface and opening animation finish before asking monitors for state.
    // Cancel a scheduled read when dismissed; never cancel a brightness write.
    onVisibleChanged: {
        if (visible && (controlCentre || !loaded)) refreshAfterOpen.restart();
        if (!visible) { refreshAfterOpen.stop(); detailsExpanded = false; }
    }
    Component.onCompleted: if (visible) refreshAfterOpen.restart()
    Timer {
        id: refreshAfterOpen
        interval: Math.max(350, AuroraTheme.tokens.motionPanel + 100)
        onTriggered: if (root.visible && root.pending < 0) root.read()
    }
    Timer {id:debounce;interval:200;onTriggered:root.commit()}
    Process {
        id:worker
        stdout:StdioCollector {onStreamFinished:{try {let d=JSON.parse(text);root.loaded=true;root.error=d.error || "";root.monitors=d.brightnessMonitors || [];root.available=root.monitors.some(m=>m.available);root.mixed=!!d.mixed;if(root.pending<0)root.level=d.brightness || 0;}catch(e){root.error=root.controlCentre?"Could not read display brightness.":"Could not read monitor brightness. Try Refresh.";root.loaded=true;}}}
        onExited:{if(root.pending>=0)Qt.callLater(()=>{if(root && typeof root.commit==="function")root.commit()})}
    }
    ColumnLayout {
        id:content;x:root.slim?0:root.controlCentre?12:14;y:x;width:parent.width-2*x;spacing:8
        RowLayout {
            visible:!root.slim;Layout.fillWidth:true;spacing:10
            Rectangle {visible:root.controlCentre;Layout.preferredWidth:32;Layout.preferredHeight:32;radius:palette.radiusControl;color:palette.iconWell;AuroraIcon {anchors.centerIn:parent;width:20;height:20;iconName:"displays";colored:UiPreferences.colorfulControls}}
            Text {Layout.fillWidth:true;text:root.controlCentre?"Displays":"Brightness · all displays";color:palette.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.controlCentre?palette.typeBody:UiPreferences.fontSize(14);font.weight:root.controlCentre?Font.Medium:Font.DemiBold}
            DisclosureButton {objectName:"controlDisplaysDetails";visible:root.controlCentre;section:"Displays";expanded:root.detailsExpanded;onClicked:root.detailsExpanded=!root.detailsExpanded}
            PanelButton {visible:!root.controlCentre;label:"Refresh";quiet:true;implicitHeight:40;enabled:!worker.running;onClicked:root.read()}
        }
        RowLayout {
            Layout.fillWidth:true;spacing:root.slim?10:5
            // Same 32 px slot and 20 px line icon as the Control Centre volume row.
            Item {visible:root.slim;Layout.preferredWidth:32;Layout.preferredHeight:32
                AuroraIcon {anchors.centerIn:parent;width:20;height:20;iconName:"brightness";colored:false;opacity:root.available?1:0.5}
                AuroraToolTip {visible:brightnessHover.hovered;text:"Brightness · all displays"}
                HoverHandler {id:brightnessHover}}
            AuroraSlider {motionDuration:palette.motionFast;accentColor:palette.blue;id:slider;wideTrack:root.slim;implicitHeight:root.slim?28:48;objectName:"linkedBrightnessSlider";Layout.fillWidth:true;from:0;to:100;stepSize:1;value:root.level;enabled:root.available;Accessible.name:"Brightness on all monitors";onMoved:{root.level=Math.round(value);root.pending=root.level;debounce.restart();}}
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
        Text {visible:!root.controlCentre&&(!root.compact||root.error!==""||!root.loaded);Layout.fillWidth:true;text:root.error || (!root.loaded?"Checking monitors…":worker.running?(root.writing?"Updating all monitors…":"Checking monitors…"):root.controlCentre&&!root.available?"Brightness control unavailable":root.monitors.length+" displays · "+(root.mixed?"mixed brightness":"linked brightness"));color:root.error?palette.red:palette.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(12);wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight}
        Text {visible:root.controlCentre&&!root.detailsExpanded&&(root.error!==""||(root.loaded&&!root.available));Layout.fillWidth:true;text:root.error||"Brightness control unavailable";color:root.error?palette.red:palette.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:palette.typeDetail;wrapMode:Text.WordWrap}
        DisclosureContent {Layout.fillWidth:true;expanded:root.controlCentre&&root.detailsExpanded
        Text {visible:true;Layout.fillWidth:true;text:root.error || (!root.loaded?"Checking monitors…":worker.running?(root.writing?"Updating all monitors…":"Checking monitors…"):root.controlCentre&&!root.available?"Brightness control unavailable":root.monitors.length+" displays · "+(root.mixed?"mixed brightness":"linked brightness"));color:root.error?palette.red:palette.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(12);wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight}
            PanelButton {objectName:"controlDisplaySettings";Layout.fillWidth:true;label:"Display settings";motionDuration:palette.motionFast;onClicked:DesktopNavigation.navigate("navigate","settings","displays")}
        }
    }
}
