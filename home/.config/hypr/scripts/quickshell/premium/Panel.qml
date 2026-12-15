import QtQuick
import QtQuick.Effects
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
    property bool activityPending: false
    property real activityY: headerHeight
    readonly property int panelPadding: compactChrome ? palette.spaceMedium + palette.spaceUnit : palette.spaceLarge
    property bool showBack: !embedded && DesktopNavigation.canGoBack
    property bool sidebarLayout: false
    property bool resizable: false
    property bool maximized: false
    signal resizeRequested(real dx, real dy)
    signal maximizeRequested()
    signal moveRequested(real dx, real dy)
    default property alias content: body.data
    property alias headerActions: headerActionsRow.data
    property color panelColor: palette.panel
    color: embedded ? "transparent" : panelColor
    gradient: embedded ? null : surfaceGradient
    Gradient {
        id: surfaceGradient
        GradientStop { position: 0; color: UiPreferences.highContrast ? root.panelColor : Qt.tint(root.panelColor, Qt.alpha(NovaColors.onyx ? "#cdcdcd" : root.accentColor, 0.075)) }
        GradientStop { position: 0.48; color: root.panelColor }
        GradientStop { position: 1; color: root.panelColor }
    }
    RectangularShadow {
        parent: root
        anchors.fill: parent
        visible: !root.embedded && !UiPreferences.highContrast
        z: -1
        radius: root.radius
        offset: Qt.vector2d(0, 8)
        blur: 28
        color: "#60000000"
    }
    radius: palette.panelRadius
    border.width: embedded ? 0 : 1
    border.color: palette.panelOutline
    focus: true
    MenuTheme { id: palette }
    // Native Qt controls (spin boxes, switches, combo popups) inherit this
    // palette. Release the binding when the wallpaper or contrast mode changes.
    Binding {
        target: root
        property: "palette"
        when: NovaColors.onyx
        value: Palette {
            window: root.theme.panel
            windowText: root.theme.text
            base: root.theme.mantle
            alternateBase: root.theme.surface0
            text: root.theme.text
            button: root.theme.surface0
            buttonText: root.theme.text
            highlight: root.theme.blue
            highlightedText: root.theme.onAccent
            placeholderText: root.theme.subtext1
            light: root.theme.surface2
            mid: root.theme.surface1
            dark: root.theme.crust
        }
    }
    function back() { DesktopNavigation.navigate("back"); }
    function close() { DesktopNavigation.navigate("close"); }
    function open(name, arg) {
        DesktopNavigation.navigate("navigate", name, arg);
    }
    Keys.onEscapePressed: event => { close(); event.accepted = true }
    readonly property bool hasSubtitle: purpose.trim().length > 0
    readonly property real headerHeight: !showHeader ? 0 : Math.max(
        embedded ? (hasSubtitle ? 64 : 40) : (hasSubtitle ? 80 : 64),
        headerLabels.implicitHeight + panelPadding)
    Item {
        visible:root.showHeader
        x:root.panelPadding;y:0;width:parent.width-root.panelPadding*2;height:root.headerHeight
        RowLayout {
            anchors.fill:parent;spacing:palette.spaceRow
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
            Rectangle {
                visible: root.headerIcon !== "" && !root.showBack
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                radius: 12
                color: palette.iconWell
                AuroraIcon { anchors.centerIn: parent; width: 21; height: 21; iconName: root.headerIcon }
            }
            ColumnLayout {
                id:headerLabels;Layout.fillWidth:true;Layout.minimumWidth:0;spacing:palette.spaceUnit
                Text {Layout.fillWidth:true;text:root.title;textFormat:Text.PlainText;color:palette.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing-0.25;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:palette.typeTitle;font.weight:Font.DemiBold;wrapMode:Text.WordWrap;maximumLineCount:2;elide:Text.ElideRight}
                Text {visible:root.hasSubtitle;Layout.fillWidth:true;text:root.purpose;textFormat:Text.PlainText;color:palette.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:palette.detailTextSize;lineHeight:UiPreferences.lineHeight;wrapMode:Text.WordWrap;maximumLineCount:2;elide:Text.ElideRight}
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
                background:Rectangle {radius:palette.radiusControl;color:palette.controlSurface(maximizeButton.down,maximizeButton.hovered,false,true);border.width:maximizeButton.visualFocus?2:0;border.color:palette.focusRing;Behavior on color {ColorAnimation {duration:palette.motionFast;easing.type:Easing.OutQuad}}}
                AuroraToolTip {visible:maximizeButton.hovered||maximizeButton.visualFocus;text:maximizeButton.Accessible.name}
            }
            ToolButton {
                id:closeButton;objectName:"menuClose";visible:!root.embedded
                Layout.preferredWidth:Math.max(40,Math.round(40*UiPreferences.densityFactor));Layout.preferredHeight:Layout.preferredWidth;hoverEnabled:true;padding:(Layout.preferredWidth-20)/2;focusPolicy:Qt.StrongFocus
                Accessible.name:"Close "+root.title;onClicked:root.close()
                Keys.onReturnPressed:event=>{if(enabled)clicked();event.accepted=true}
                Keys.onEnterPressed:event=>{if(enabled)clicked();event.accepted=true}
                contentItem:AuroraIcon {iconName:"close";colored:false}
                background: Rectangle {
                    radius: height / 2
                    color: closeButton.hovered || closeButton.down
                        ? palette.controlSurface(closeButton.down, closeButton.hovered, false, true)
                        : Qt.alpha(palette.text, 0.055)
                    border.width: closeButton.visualFocus ? 2 : 0
                    border.color: palette.focusRing
                    Behavior on color { ColorAnimation { duration: palette.motionFast } }
                }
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
    
    Rectangle {visible:!root.embedded&&root.showHeader&&!root.sidebarLayout;x:root.panelPadding;y:root.headerHeight;width:parent.width-root.panelPadding*2;height:1;color:palette.cardOutline}
    MouseArea {
        parent:root;objectName:"menuResizeGrip";visible:root.resizable&&!root.maximized&&!root.embedded;z:20
        anchors.right:parent.right;anchors.bottom:parent.bottom;width:26;height:26
        cursorShape:Qt.SizeFDiagCursor;property point lastPoint
        Accessible.name:"Resize menu from bottom right"
        onPressed:mouse=>lastPoint=mapToGlobal(mouse.x,mouse.y)
        onPositionChanged:mouse=>{if(pressed){let p=mapToGlobal(mouse.x,mouse.y);root.resizeRequested(p.x-lastPoint.x,p.y-lastPoint.y);lastPoint=p;}}
        Text {anchors.centerIn:parent;text:"◢";font.pixelSize:UiPreferences.fontSize(14);color:palette.subtext0}
    }
    // Overlay the divider so a slow operation never moves the controls.
    Rectangle {
        id: activity
        objectName: "menuActivity"
        z: 2
        x: root.panelPadding
        y: root.activityY
        width: Math.max(0, root.width - 2 * x)
        height: 2
        radius: 1
        color: Qt.alpha(root.accentColor, 0.16)
        property bool ready: false
        visible: opacity > 0
        opacity: ready && root.activityPending ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: palette.motionFast } }
        Timer {
            interval: 220
            running: root.activityPending && root.visible && !activity.ready
            onTriggered: activity.ready = true
        }
        Connections {
            target: root
            function onActivityPendingChanged() { activity.ready = false }
            function onVisibleChanged() { if (!root.visible) activity.ready = false }
        }
        Rectangle {
            property real phase: 0
            width: parent.width / 3
            x: (parent.width - width) * (UiPreferences.reducedMotion ? 0.5 : phase)
            height: parent.height
            radius: parent.radius
            color: root.accentColor
            SequentialAnimation on phase {
                running: activity.visible && !UiPreferences.reducedMotion
                loops: Animation.Infinite
                NumberAnimation { to: 1; duration: 850; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0; duration: 850; easing.type: Easing.InOutSine }
            }
        }
    }
    Item {id:body;x:root.sidebarLayout?0:root.embedded?0:root.panelPadding;y:root.headerHeight+(root.sidebarLayout?0:root.embedded?(root.showHeader?8:0):root.compactChrome?palette.spaceMedium:root.panelPadding);width:parent.width-x*2;height:Math.max(0,parent.height-y-(root.sidebarLayout?0:root.embedded?0:root.panelPadding));clip:true}
}
