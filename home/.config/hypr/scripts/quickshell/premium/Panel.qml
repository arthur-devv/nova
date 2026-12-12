import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import "../"
Rectangle {
    id: root
    property var notifModel:null
    property var liveNotifs:null
    property real layoutWidth: width
    property real layoutHeight: height
    property alias theme: palette
    property color accentColor: palette.blue
    property string headerIcon: ""
    property string title: ""
    property string subtitle: ""
    readonly property string purpose: subtitle
    property bool embedded: false
    property bool compactChrome: true
    property bool showHeader: true
    readonly property int panelPadding: compactChrome ? 20 : 24
    property bool showBack: !embedded && DesktopNavigation.canGoBack
    property bool sidebarLayout: false
    property bool resizable: false
    property bool maximized: false
    signal resizeRequested(real dx, real dy)
    signal maximizeRequested()
    signal moveRequested(real dx, real dy)
    default property alias content: body.data
    property alias headerActions: headerActionsRow.data
    // Opt-in background override. Panels that must sit flush against another
    // surface (the Sound panel matches the bar) set this; everything else keeps
    // the shared translucent panel colour.
    property color panelColor: palette.panel
    color: embedded ? "transparent" : panelColor
    gradient: embedded ? null : surfaceGradient
    Gradient {
        id: surfaceGradient
        GradientStop {position:0;color:UiPreferences.highContrast?root.panelColor:Qt.tint(root.panelColor,Qt.alpha(palette.text,0.035))}
        GradientStop {position:0.42;color:root.panelColor}
        GradientStop {position:1;color:root.panelColor}
    }
    radius: palette.panelRadius
    border.width: embedded ? 0 : 1
    border.color: palette.panelOutline
    focus: true
    MenuTheme { id: palette }
    function back() { DesktopNavigation.navigate("back"); }
    function close() { DesktopNavigation.navigate("close"); }
    function open(name, arg) {
        DesktopNavigation.navigate("navigate", name, arg);
    }
    Keys.onEscapePressed: event => { close(); event.accepted = true }
    readonly property bool hasSubtitle: purpose.trim().length > 0
    readonly property real headerHeight: !showHeader ? 0 : Math.max(embedded ? (hasSubtitle ? (compactChrome?64:72) : (compactChrome?40:48)) : (hasSubtitle ? (compactChrome?72:84) : (compactChrome?48:56)), headerLabels.implicitHeight + (compactChrome?20:24))
    Rectangle {visible:!root.embedded; x:root.radius;y:1;width:parent.width-root.radius*2;height:1;radius:0;color:Qt.alpha(palette.text,0.07)}
    Item {
        visible:root.showHeader
        x:root.panelPadding;y:0;width:parent.width-root.panelPadding*2;height:root.headerHeight
        RowLayout {
            anchors.fill:parent;spacing:12
            ToolButton {
                id:backButton;visible:root.showBack;objectName:"menuBack"
                Layout.preferredWidth:Math.max(40,Math.round(40*UiPreferences.densityFactor));Layout.preferredHeight:Layout.preferredWidth;hoverEnabled:true;padding:(Layout.preferredWidth-20)/2;focusPolicy:Qt.StrongFocus
                Accessible.name:"Back to previous menu";onClicked:root.back()
                Keys.onReturnPressed:event=>{if(enabled)clicked();event.accepted=true}
                Keys.onEnterPressed:event=>{if(enabled)clicked();event.accepted=true}
                contentItem:AuroraIcon {iconName:"bar-chevron-down";colored:false;rotation:90}
                background:Rectangle {radius:palette.radiusControl;color:palette.controlSurface(backButton.down,backButton.hovered,false,true);border.width:backButton.visualFocus?2:0;border.color:palette.focusRing;Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion?0:palette.motionFast}}}
                AuroraToolTip {visible:(backButton.hovered||backButton.visualFocus);text:"Back"}
            }
            Rectangle {visible:root.headerIcon!=="";Layout.preferredWidth:32;Layout.preferredHeight:32;radius:10;color:UiPreferences.highContrast?palette.surface1:palette.iconWell
                AuroraIcon {anchors.centerIn:parent;width:20;height:20;iconName:root.headerIcon;colored:false}
            }
            ColumnLayout {
                id:headerLabels;Layout.fillWidth:true;spacing:4
                Text {Layout.fillWidth:true;text:root.title;textFormat:Text.PlainText;color:palette.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:palette.typeTitle;font.weight:Font.DemiBold;wrapMode:Text.WordWrap;maximumLineCount:2;elide:Text.ElideRight}
                Text {visible:root.hasSubtitle;Layout.fillWidth:true;text:root.purpose;textFormat:Text.PlainText;color:palette.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:palette.detailTextSize;wrapMode:Text.WordWrap;maximumLineCount:2;elide:Text.ElideRight}
            }
            // Opt-in slot for panel-specific header controls (e.g. a settings or
            // overflow button). Empty by default, so other panels are unaffected.
            Row {id:headerActionsRow;spacing:4;Layout.alignment:Qt.AlignVCenter}
            ToolButton {
                id:maximizeButton;objectName:"menuMaximize";visible:root.resizable&&!root.embedded
                Layout.preferredWidth:40;Layout.preferredHeight:40;hoverEnabled:true;focusPolicy:Qt.StrongFocus
                Accessible.name:root.maximized?"Restore menu size":"Maximise menu"
                onClicked:root.maximizeRequested()
                contentItem:Text {text:root.maximized?"❐":"□";color:palette.text;font.pixelSize:UiPreferences.fontSize(24);horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter}
                background:Rectangle {radius:palette.radiusControl;color:palette.controlSurface(maximizeButton.down,maximizeButton.hovered,false,true);border.width:maximizeButton.visualFocus?2:0;border.color:palette.focusRing}
                AuroraToolTip {visible:maximizeButton.hovered||maximizeButton.visualFocus;text:maximizeButton.Accessible.name}
            }
            ToolButton {
                id:closeButton;objectName:"menuClose";visible:!root.embedded
                Layout.preferredWidth:Math.max(40,Math.round(40*UiPreferences.densityFactor));Layout.preferredHeight:Layout.preferredWidth;hoverEnabled:true;padding:(Layout.preferredWidth-20)/2;focusPolicy:Qt.StrongFocus
                Accessible.name:"Close "+root.title;onClicked:root.close()
                Keys.onReturnPressed:event=>{if(enabled)clicked();event.accepted=true}
                Keys.onEnterPressed:event=>{if(enabled)clicked();event.accepted=true}
                contentItem:AuroraIcon {iconName:"close";colored:false}
                background:Rectangle {radius:palette.radiusControl;color:palette.controlSurface(closeButton.down,closeButton.hovered,false,true);border.width:closeButton.visualFocus?2:0;border.color:palette.focusRing;Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion?0:palette.motionFast}}}
                AuroraToolTip {visible:(closeButton.hovered||closeButton.visualFocus);text:"Close · Esc"}
            }
        }
    }
    MouseArea {
        visible:root.sidebarLayout&&!root.embedded
        x:root.showBack?180:140;y:1;width:Math.max(0,parent.width-x-(root.resizable?120:70));height:root.headerHeight-2
        property point lastPoint
        onDoubleClicked:if(root.resizable)root.maximizeRequested()
        onPressed:mouse=>lastPoint=mapToGlobal(mouse.x,mouse.y)
        onPositionChanged:mouse=>{if(pressed){let p=mapToGlobal(mouse.x,mouse.y);root.moveRequested(p.x-lastPoint.x,p.y-lastPoint.y);lastPoint=p}}
    }
    
    Rectangle {visible:!root.embedded&&root.showHeader;x:root.panelPadding;y:root.headerHeight;width:parent.width-root.panelPadding*2;height:1;color:palette.cardOutline}
    MouseArea {
        parent:root;objectName:"menuResizeGrip";visible:root.resizable&&!root.maximized&&!root.embedded;z:20
        anchors.right:parent.right;anchors.bottom:parent.bottom;width:26;height:26
        cursorShape:Qt.SizeFDiagCursor;property point lastPoint
        Accessible.name:"Resize menu from bottom right"
        onPressed:mouse=>lastPoint=mapToGlobal(mouse.x,mouse.y)
        onPositionChanged:mouse=>{if(pressed){let p=mapToGlobal(mouse.x,mouse.y);root.resizeRequested(p.x-lastPoint.x,p.y-lastPoint.y);lastPoint=p;}}
        Text {anchors.centerIn:parent;text:"◢";font.pixelSize:UiPreferences.fontSize(14);color:palette.subtext0}
    }
    Item {id:body;x:root.sidebarLayout?0:root.embedded?0:root.panelPadding;y:root.headerHeight+(root.sidebarLayout?0:root.embedded?8:root.compactChrome?16:20);width:parent.width-x*2;height:Math.max(0,parent.height-y-(root.sidebarLayout?0:root.embedded?0:root.panelPadding));clip:true}
}
