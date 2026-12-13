import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "../"
Panel {
    id: root
    headerIcon:showSettings?"power":"settings"
    accentColor:theme.blue
    headerActions: [
        ToolButton {
            id: more
            objectName: "controlMenu"
            visible: !root.showSettings
            implicitWidth: 40; implicitHeight: 40
            hoverEnabled: true
            focusPolicy: Qt.StrongFocus
            Accessible.name: "More controls"
            onClicked: panelMenu.popup(more, width - panelMenu.width, height + 6)
            contentItem: Row {
                spacing: 4
                leftPadding: (width - 20) / 2
                topPadding: (height - 4) / 2
                Repeater { model: 3; Rectangle { width: 4; height: 4; radius: 2; color: root.theme.text } }
            }
            background: Rectangle {
                radius: height / 2
                color: root.theme.controlSurface(more.down, more.hovered, panelMenu.visible, true)
                border.width: more.visualFocus ? 2 : 0
                border.color: root.theme.focusRing
            }
            AuroraToolTip { visible: more.hovered && !panelMenu.visible; text: more.Accessible.name }
        }
    ]
    showHeader: true
    radius: theme.radiusPanel
    border.width: 1
    border.color: theme.panelOutline

    title: showSettings ? "Power" : showTools ? "More controls" : "Control Centre"
    onVisibleChanged:if(!visible){pendingPower="";showSettings=false;showTools=false}
    subtitle: ""
    property string actionError: ""
    property alias pendingPower: powerControls.pendingAction
    property bool showSettings: false
    property string recoveryMessage: ""
    property bool recoveryFailed: false
    property bool wifi: false
    property string wifiPresent: "unknown"
    readonly property bool useEthernet:ethernet||wifiPresent==="0"
    property bool ethernet: false
    property bool stateLoaded: false
    property bool stateFailed: false
    property bool volumeKnown: false
    property bool wifiKnown: false
    property bool btKnown: false
    property string ssid: ""
    property string outputName: ""
    property bool bluetooth: false
    property string device: ""
    readonly property bool quiet: AuroraControl.quietEnabled
    property bool quietChanging: false
    property int volume: 0
    property bool muted: false
    property bool micKnown: false
    property bool micMuted: false
    Process {
        id: reader
        command: ["bash", Quickshell.env("HOME") + "/.config/hypr/scripts/quickshell/controlcenter/state.sh", "--connectivity-only"]
        running: true
        stdout: StdioCollector { onStreamFinished: {
            root.stateLoaded = text.includes("quiet=");
            root.stateFailed = !root.stateLoaded;
            for (let line of text.trim().split("\n")) {
                let split = line.indexOf("="), key = line.slice(0,split), val = line.slice(split+1)
                if (key === "wifi") { root.wifiKnown = val !== "unknown"; root.wifi = val === "on" }
                if (key === "wifi_present") root.wifiPresent = val
                if (key === "ethernet") root.ethernet = val === "on"
                if (key === "output") root.outputName = val
                if (key === "ssid") root.ssid = val
                if (key === "bt") { root.btKnown = val !== "unknown"; root.bluetooth = val === "on" }
                if (key === "btdev") root.device = val
            }
        } }
    }
    function syncAudio(){root.volumeKnown=AudioService.available&&!!AudioService.output;root.micKnown=AudioService.available&&!!AudioService.input;if(root.volumeKnown&&!volumeSlider.pressed&&!volumeCommit.running){root.outputName=AudioService.output.description;root.volume=Math.round(AudioService.output.volume);root.muted=AudioService.output.mute;}if(root.micKnown)root.micMuted=AudioService.input.mute;}
    Component.onCompleted:syncAudio()
    Connections{target:AudioService;function onOutputsChanged(){root.syncAudio();}function onInputsChanged(){root.syncAudio();}function onErrorChanged(){root.syncAudio();}}
    Timer { interval: 5000; repeat: true; running: root.visible; onTriggered: { if(!reader.running) reader.running = true } }
    Timer { id: volumeCommit; interval: 80; onTriggered: Quickshell.execDetached(["wpctl","set-volume","@DEFAULT_AUDIO_SINK@",root.volume + "%"]) }

    // The power sheet stays anchored to the bar as the confirmation replaces the grid.
    readonly property real preferredPanelHeight: showSettings
        ? headerHeight + theme.spaceMedium + powerView.implicitHeight + panelPadding : 0
    showBack: showSettings || showTools || DesktopNavigation.canGoBack
    function back() {
        if (showSettings) { powerControls.reset(); showSettings = false }
        else if (showTools) showTools = false
        else DesktopNavigation.navigate("back")
    }
    function performPower(action) {
        if(powerAction.running)return;
        actionError="";
        powerAction.command=["python3",Quickshell.env("HOME")+"/.config/hypr/scripts/desktop-settings.py","power",action];
        powerAction.running=true;
    }
    onShowSettingsChanged: {powerControls.reset();if(showSettings)Qt.callLater(()=>{powerControls.forceActiveFocus();});}
    property bool showTools:false
    function revealBottom() {}
    component ConnectionTile:Button {
        id:entry
        property string label:""
        property string detail:""
        property string symbol:""
        property color tint:root.theme.blue
        property bool connected:false
        implicitHeight:Math.max(68,connectionContent.implicitHeight+20);padding:10;hoverEnabled:true;focusPolicy:Qt.StrongFocus
        Accessible.name:label+", "+detail
        Keys.onReturnPressed:clicked()
        Keys.onEnterPressed:clicked()
        background:Rectangle {radius:root.theme.radiusCard;color:entry.down?root.theme.surface1:entry.hovered?root.theme.surface0:entry.connected?Qt.alpha(entry.tint,0.07):Qt.alpha(root.theme.surface0,0.65);border.width:entry.visualFocus?2:1;border.color:entry.visualFocus?root.theme.focusRing:entry.hovered?root.theme.hoverOutline:entry.connected?Qt.alpha(entry.tint,0.22):root.theme.outline;Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion ? 0 : AuroraTheme.tokens.motionFast}}}
        AuroraToolTip {visible:(entry.hovered||entry.visualFocus)&&(connectionLabel.truncated||connectionDetail.truncated);text:entry.Accessible.name}
        contentItem:RowLayout {id:connectionContent;spacing:8
            Rectangle {Layout.preferredWidth:36;Layout.preferredHeight:36;radius:root.theme.radiusControl;color:Qt.alpha(entry.tint,entry.connected?.18:.07)
                AuroraIcon {anchors.centerIn:parent;width:20;height:20;iconName:entry.symbol;colored:UiPreferences.colorfulControls}}
            ColumnLayout {Layout.fillWidth:true;spacing:4
                Text {id:connectionLabel;Layout.fillWidth:true;text:entry.label;color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeBody;font.weight:Font.Medium;elide:Text.ElideRight}
                Text {id:connectionDetail;Layout.fillWidth:true;text:entry.detail;textFormat:Text.PlainText;color:entry.connected?entry.tint:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail;elide:Text.ElideRight}}
            Text {text:"›";color:root.theme.subtext1;font.pixelSize:UiPreferences.fontSize(20)}
        }
    }
    component FocusControl:Button {
        id:entry
        property string label:""
        property string symbol:""
        property bool selected:false
        readonly property color tint:root.theme.blue
        // Matches ConnectionTile's weight (68px / radiusCard / 36px icon well) so the
        // 2x2 grid reads as one row of tiles rather than two different control types.
        implicitHeight:Math.max(68,focusContent.implicitHeight+20);padding:10;hoverEnabled:true;focusPolicy:Qt.StrongFocus
        Accessible.name:label+", "+(selected?"On":"Off")
        Keys.onReturnPressed:clicked()
        Keys.onEnterPressed:clicked()
        contentItem:RowLayout {id:focusContent;spacing:8
            Rectangle {Layout.preferredWidth:36;Layout.preferredHeight:36;radius:root.theme.radiusControl;color:Qt.alpha(entry.tint,entry.selected?.18:.07)
                AuroraIcon {anchors.centerIn:parent;width:20;height:20;iconName:entry.symbol;colored:UiPreferences.colorfulControls}}
            ColumnLayout {Layout.fillWidth:true;spacing:4
                Text {Layout.fillWidth:true;text:entry.label;color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeBody;font.weight:Font.Medium;elide:Text.ElideRight}
                Text {Layout.fillWidth:true;text:entry.selected?"On":"Off";color:entry.selected?entry.tint:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail;elide:Text.ElideRight}}
            // Switch indicator mirrors PanelCheckBox, so the same affordance looks the
            // same here as in the notifications panel.
            Rectangle {
                Layout.preferredWidth:38;Layout.preferredHeight:22;radius:11
                color:entry.selected?entry.tint:root.theme.surface2
                border.width:1;border.color:entry.selected?entry.tint:root.theme.controlOutline
                Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion?0:root.theme.motionFast}}
                Rectangle {x:entry.selected?18:2;y:2;width:18;height:18;radius:9;color:entry.selected?AuroraTheme.onAccent(entry.tint):root.theme.text
                    Behavior on x {NumberAnimation {duration:UiPreferences.reducedMotion?0:root.theme.motionFast;easing.type:Easing.OutCubic}}}
            }
        }
        background:Rectangle {radius:root.theme.radiusCard;color:entry.down?root.theme.surface1:entry.hovered?root.theme.surface0:entry.selected?Qt.alpha(entry.tint,0.07):Qt.alpha(root.theme.surface0,0.65);border.width:entry.visualFocus?2:1;border.color:entry.visualFocus?root.theme.focusRing:entry.hovered?root.theme.hoverOutline:entry.selected?Qt.alpha(entry.tint,0.22):root.theme.outline;Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion ? 0 : AuroraTheme.tokens.motionFast}}}
    }
    component QuickControl: ToolButton {
        id: quick
        property string symbol: ""
        property string label: ""
        property bool selected: false
        property bool transport: false
        property color badgeColor: root.theme.blue
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        property string caption: ""
        implicitHeight: Math.max(76, captionText.implicitHeight + 50)
        opacity: enabled ? 1 : root.theme.disabledOpacity
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        Accessible.name: label
        contentItem: Item {
            Text {
                visible: quick.transport
                anchors.centerIn: parent
                text: quick.transport ? quick.symbol : ""
                font.family: "Iosevka Nerd Font"
                font.pixelSize: 18
                color: quick.selected ? quick.badgeColor : root.theme.text
            }
            Column {
                visible: !quick.transport
                anchors.centerIn: parent
                width: parent.width
                spacing: 8
                AuroraIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 23; height: 23
                    iconName: quick.transport ? "" : quick.symbol
                    colored: false
                }
                Text {
                    id: captionText
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: quick.caption
                    color: quick.selected ? quick.badgeColor : root.theme.text
                    font.family: UiPreferences.fontFamily
                    font.pixelSize: root.theme.typeDetail
                    font.weight: Font.Medium
                }
            }
        }
        background: Rectangle {
            radius: root.theme.radiusCard
            color: quick.selected
                ? Qt.tint(root.theme.cardHighlight, Qt.alpha(quick.badgeColor, quick.down ? 0.32 : quick.hovered ? 0.23 : 0.15))
                : quick.down || quick.hovered ? root.theme.surface1 : quick.transport ? "transparent" : root.theme.cardHighlight
            border.width: quick.visualFocus ? 2 : quick.transport ? 0 : 1
            border.color: quick.visualFocus ? root.theme.focusRing
                : quick.selected ? Qt.alpha(quick.badgeColor, 0.42) : quick.hovered ? root.theme.hoverOutline : root.theme.cardOutline
            Behavior on color { ColorAnimation { duration: root.theme.motionFast } }
        }
        AuroraToolTip {visible:quick.hovered||quick.visualFocus;text:quick.label}
    }
    // Collapsible section: height and opacity ease together when `shown` changes, so
    // sections appear and disappear without the layout jumping. Content goes in a
    // ColumnLayout whose implicit height drives the open height.
    component Reveal:Item {
        id:reveal
        property bool shown:true
        default property alias content:revealColumn.data
        readonly property real targetHeight:shown?revealColumn.implicitHeight:0
        property real shownHeight:targetHeight
        Behavior on shownHeight {NumberAnimation {duration:UiPreferences.reducedMotion?0:root.theme.motionPanel;easing.type:Easing.OutCubic}}
        Layout.fillWidth:true;Layout.preferredHeight:shownHeight;implicitHeight:shownHeight
        visible:shownHeight>0.5
        opacity:shown?1:0
        Behavior on opacity {NumberAnimation {duration:UiPreferences.reducedMotion?0:(reveal.shown?root.theme.motionPanel:AuroraTheme.tokens.motionExit)}}
        clip:true
        ColumnLayout {id:revealColumn;width:reveal.width;spacing:0}
    }
    // Connected devices of one kind (Bluetooth audio, controllers). Hidden while the
    // model is empty; cards fade and the section height eases as devices come and go.
    component DeviceList:ListView {
        id:deviceList
        Layout.fillWidth:true;Layout.preferredHeight:shownHeight
        property real shownHeight:contentHeight
        Behavior on shownHeight {NumberAnimation {duration:UiPreferences.reducedMotion?0:root.theme.motionPanel;easing.type:Easing.OutCubic}}
        visible:count>0||shownHeight>0.5
        interactive:false;clip:true;spacing:root.theme.spaceSmall
        add:Transition {NumberAnimation {property:"opacity";from:0;to:1;duration:UiPreferences.reducedMotion?0:root.theme.motionPanel;easing.type:Easing.OutCubic}}
        remove:Transition {NumberAnimation {property:"opacity";to:0;duration:UiPreferences.reducedMotion?0:AuroraTheme.tokens.motionExit}}
        displaced:Transition {NumberAnimation {properties:"y";duration:UiPreferences.reducedMotion?0:root.theme.motionPanel;easing.type:Easing.OutCubic}}
    }
    // Top to bottom: notifications (the only flexible section; it scrolls inside),
    // Do Not Disturb, sound and display levels, media (only while a player is active),
    // Bluetooth audio devices, controllers, quick settings.
    // Everything below the list keeps its natural height, so quick settings stay
    // anchored to the bottom edge at any panel height.
    ColumnLayout {
        visible: !root.showSettings
        anchors.fill: parent
        spacing: root.theme.spaceSmall + root.theme.spaceUnit
        NotificationsPopup {id:notificationCentre;visible:!root.showTools;embedded:true;referenceStyle:true;showQuietControl:false;Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumHeight:120;Layout.preferredHeight:120;notifModel:root.notifModel;liveNotifs:root.liveNotifs}
        ScrollView {
            visible:root.showTools;Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumHeight:120;Layout.preferredHeight:120;contentWidth:availableWidth;clip:true
            ColumnLayout {width:parent.width;spacing:8
                FocusControl {Layout.fillWidth:true;label:"Keep Awake";symbol:"awake";selected:KeepAwake.enabled;onClicked:KeepAwake.enabled=!KeepAwake.enabled}
                PerformanceControl {Layout.fillWidth:true}
                NavigationRow {Layout.fillWidth:true;title:"Media settings";iconName:"sound";onClicked:root.open("music")}
                NavigationRow {Layout.fillWidth:true;title:"Your day";iconName:"calendar";onClicked:root.open("lifedashboard")}
                NavigationRow {Layout.fillWidth:true;title:"Reading & comfort";iconName:"reading";onClicked:root.open("settings","reading")}
                NavigationRow {Layout.fillWidth:true;title:"Window overview";iconName:"displays";onClicked:root.open("windowoverview")}
                NavigationRow {Layout.fillWidth:true;title:"Desktop status";iconName:"health";onClicked:root.open("settings","recovery")}
                PanelButton {label:"Take screenshot";Layout.fillWidth:true;onClicked:{Quickshell.execDetached(["bash","-c",'sleep 0.6; exec bash "$1"',"desktop-screenshot",Quickshell.env("HOME")+"/.config/hypr/scripts/screenshot-current-monitor.sh"]);root.close();}}
            }
        }
        // Sections between the list and quick settings keep their natural height.
        // When a short screen cannot fit them alongside the list's minimum, this area
        // scrolls instead of pushing quick settings out of view.
        Flickable {
            id:middleSections;objectName:"controlMiddle"
            Layout.fillWidth:true;Layout.fillHeight:true
            Layout.minimumHeight:0;Layout.preferredHeight:middleColumn.implicitHeight;Layout.maximumHeight:middleColumn.implicitHeight
            contentWidth:width;contentHeight:middleColumn.implicitHeight
            clip:true;boundsBehavior:Flickable.StopAtBounds;interactive:contentHeight>height+1
            ScrollBar.vertical:MenuScrollBar {visible:middleSections.interactive}
            ColumnLayout {
                // Leave a gutter for the scroll bar only when it is shown, as the list above does.
                id:middleColumn;width:middleSections.width-(middleSections.interactive?10:0)
                spacing:root.theme.spaceSmall + root.theme.spaceUnit
            QuietControl {visible:!root.showTools;Layout.fillWidth:true;theme:root.theme;showTimerButton:false}
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: levels.implicitHeight + 24
                radius: root.theme.radiusCard
                color: root.theme.cardHighlight
                border.color: root.theme.cardOutline
                ColumnLayout {
                    id: levels
                    x: 12
                    y: 12
                    width: parent.width - 24
                    spacing: 8
                    Button {
                        id: device
                        Layout.fillWidth: true
                        implicitHeight: 30
                        hoverEnabled: true
                        Accessible.name: "Sound devices, " + text
                        text: root.outputName || "Sound devices"
                        onClicked: root.open("volume")
                        leftPadding: 0
                        rightPadding: 4
                        background: Rectangle {
                            radius: root.theme.radiusControl
                            color: device.hovered || device.visualFocus ? root.theme.surface1 : "transparent"
                            Behavior on color { ColorAnimation { duration: UiPreferences.reducedMotion ? 0 : root.theme.motionFast } }
                        }
                        contentItem: RowLayout {
                            spacing: 10
                            Item {
                                Layout.preferredWidth: 32; Layout.preferredHeight: 28
                                AuroraIcon { anchors.centerIn: parent; width: 18; height: 18; iconName: "headphones"; colored: false }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: device.text
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: root.theme.text
                                font.family: UiPreferences.fontFamily
                                font.pixelSize: UiPreferences.fontSize(12)
                                font.weight: Font.Medium
                            }
                            AuroraIcon { iconName: "bar-chevron-down"; rotation: -90; colored: false; Layout.preferredWidth: 16; Layout.preferredHeight: 16 }
                        }
                        AuroraToolTip { visible: device.hovered; text: device.text }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        ToolButton {
                            id: volumeIcon
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            padding: 0
                            hoverEnabled: true
                            Accessible.name: "Sound settings"
                            onClicked: root.open("volume")
                            // Line icon follows the level: muted, silent, low, high.
                            contentItem: Item {
                                AuroraIcon {
                                    anchors.centerIn: parent; width: 20; height: 20; colored: false
                                    iconName: root.muted ? "bar-sound-muted" : root.volume === 0 ? "bar-sound-off" : root.volume < 50 ? "bar-sound-low" : "bar-sound-high"
                                    opacity: root.volumeKnown ? 1 : 0.5
                                }
                            }
                            background: Rectangle {
                                radius: root.theme.radiusControl
                                color: volumeIcon.down ? root.theme.surface2 : volumeIcon.hovered ? root.theme.surface1 : "transparent"
                                border.width: volumeIcon.visualFocus ? 2 : 0
                                border.color: root.theme.focusRing
                                Behavior on color { ColorAnimation { duration: UiPreferences.reducedMotion ? 0 : root.theme.motionFast } }
                            }
                            AuroraToolTip { visible: volumeIcon.hovered || volumeIcon.visualFocus; text: "Sound settings" }
                        }
                        AuroraSlider {id:volumeSlider;wideTrack:true;implicitHeight:28;objectName:"controlVolume";Layout.fillWidth:true;from:0;to:100;stepSize:1;value:root.volume;enabled:root.volumeKnown;accentColor:root.theme.blue;Accessible.name:"Output volume";onMoved:{root.volume=Math.round(value);volumeCommit.restart();}onPressedChanged:if(!pressed&&root.volumeKnown)volumeCommit.restart();}
                        Text {
                            Layout.preferredWidth: 44
                            horizontalAlignment: Text.AlignRight
                            text: root.volumeKnown ? root.volume + "%" : "—"
                            color: root.theme.subtext1
                            font.features: { "tnum": 1 }
                            font.family: UiPreferences.fontFamily
                            font.pixelSize: UiPreferences.fontSize(12)
                        }
                    }
                    LinkedBrightness {
                        objectName: "controlDisplays"
                        controlCentre: true
                        compact: true
                        slim: true
                        Layout.fillWidth: true
                    }
                }
            }
            // Media: shown only while a player session exists.
            Reveal {
                id:mediaSection;objectName:"controlMedia"
                shown:!root.showTools&&!!MediaService.player
            Rectangle {
                id:mediaCard
                Layout.fillWidth:true;Layout.preferredHeight:110;radius:root.theme.radiusCard;color:root.theme.cardHighlight
                border.width:1;border.color:mediaHover.hovered?root.theme.hoverOutline:"transparent";clip:true
                Behavior on border.color {ColorAnimation {duration:UiPreferences.reducedMotion?0:root.theme.motionFast}}
                HoverHandler {id:mediaHover}
                Image {anchors.fill:parent;source:MediaService.art;fillMode:Image.PreserveAspectCrop;opacity:0.3;visible:status===Image.Ready;layer.enabled:true;layer.effect:MultiEffect {blurEnabled:true;blurMax:32;blur:1.0}}
                RowLayout {
                    anchors.fill:parent;anchors.margins:14;spacing:12
                    Rectangle {
                        Layout.preferredWidth:52;Layout.preferredHeight:52;radius:root.theme.radiusControl;color:root.theme.iconWell;clip:true
                        Image {id:cover;anchors.fill:parent;source:MediaService.art;fillMode:Image.PreserveAspectCrop}
                        Text {anchors.centerIn:parent;visible:cover.status!==Image.Ready;text:"♫";font.pixelSize:28;color:root.theme.subtext0}
                    }
                    ColumnLayout {
                        Layout.fillWidth:true;spacing:5
                        Text {Layout.fillWidth:true;text:MediaService.player?(MediaService.player.trackTitle||"Unknown track"):"";textFormat:Text.PlainText;elide:Text.ElideRight;font.family:UiPreferences.fontFamily;font.pixelSize:16;font.weight:Font.DemiBold;color:root.theme.text}
                        Text {Layout.fillWidth:true;text:MediaService.player?(MediaService.player.trackArtist||MediaService.player.identity):"";textFormat:Text.PlainText;elide:Text.ElideRight;font.family:UiPreferences.fontFamily;font.pixelSize:12;color:root.theme.subtext0}
                        RowLayout {
                            visible:!!MediaService.player;Layout.fillWidth:true;spacing:2
                            QuickControl {transport:true;implicitHeight:28;symbol:"󰒟";label:"Shuffle";selected:!!MediaService.player&&MediaService.player.shuffle;enabled:!!MediaService.player&&MediaService.player.shuffleSupported;onClicked:MediaService.player.shuffle=!MediaService.player.shuffle}
                            QuickControl {transport:true;implicitHeight:28;symbol:"󰒮";label:"Previous track";enabled:!!MediaService.player&&MediaService.player.canGoPrevious;onClicked:MediaService.player.previous()}
                            QuickControl {transport:true;implicitHeight:28;symbol:MediaService.player&&MediaService.player.isPlaying?"󰏤":"󰐊";label:MediaService.player&&MediaService.player.isPlaying?"Pause":"Play";enabled:!!MediaService.player&&MediaService.player.canTogglePlaying;onClicked:MediaService.player.togglePlaying()}
                            QuickControl {transport:true;implicitHeight:28;symbol:"󰒭";label:"Next track";enabled:!!MediaService.player&&MediaService.player.canGoNext;onClicked:MediaService.player.next()}
                            QuickControl {transport:true;implicitHeight:28;symbol:"󰑖";label:"Repeat";selected:!!MediaService.player&&MediaService.player.loopState!==0;enabled:!!MediaService.player&&MediaService.player.loopSupported;onClicked:MediaService.player.loopState=(MediaService.player.loopState+1)%3}
                        }
                    }
                }
            }
            }
            // Connected Bluetooth audio devices (earbuds, headphones, speakers).
            // Battery is shown only when the device reports it over BlueZ.
            DeviceList {
                id:audioDeviceList;objectName:"controlAudioDevices"
                model:BluetoothAudio.model
                delegate:ControllerCard {
                    required property var model
                    width:ListView.view.width;theme:root.theme
                    iconName:model.iconName;name:model.name;transport:"bluetooth";percent:model.percent
                    statusText:model.active?"Bluetooth · In use":"Bluetooth · Connected"
                    showUnknownBattery:false;clickable:true;onActivated:root.open("volume")
                }
            }
            // Connected game controllers. Hidden while none are connected.
            DeviceList {
                id:controllerList;objectName:"controlControllers"
                model:ControllerService.model
                delegate:ControllerCard {
                    required property var model
                    width:ListView.view.width;theme:root.theme
                    name:model.name;transport:model.transport;percent:model.percent;charging:model.charging;full:model.full
                }
            }
            }
        }
        Text {visible:root.actionError!=="";Layout.fillWidth:true;text:root.actionError;color:root.theme.red;font.family:UiPreferences.fontFamily;font.pixelSize:12;wrapMode:Text.WordWrap}
        RowLayout {
            visible: root.showTools
            Layout.fillWidth: true
            spacing: 10
            PanelButton { Layout.fillWidth: true; Layout.preferredWidth: 1; label: "Settings"; onClicked: root.open("settings") }
            PanelButton { Layout.fillWidth: true; Layout.preferredWidth: 1; label: "Lock"; onClicked: root.performPower("lock") }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 10
            QuickControl {objectName:"controlBluetooth";caption:"Bluetooth";symbol:"bluetooth";label:"Bluetooth settings";selected:root.bluetooth;onClicked:root.open("network","bt")}
            QuickControl {objectName:"controlMic";caption:!root.micKnown ? "Mic" : root.micMuted ? "Mic off" : "Mic on";badgeColor:root.theme.red;symbol:root.micMuted?"microphone-muted":"microphone";label:root.micMuted?"Unmute microphone":"Mute microphone";selected:root.micMuted;enabled:root.micKnown&&!micToggle.running;onClicked:micToggle.running=true}
            QuickControl {objectName:"controlMute";caption:root.muted ? "Muted" : "Sound";badgeColor:root.theme.red;symbol:root.muted?"bar-sound-muted":"bar-sound-high";label:root.muted?"Unmute speakers":"Mute speakers";selected:root.muted;enabled:root.volumeKnown;onClicked:Quickshell.execDetached(["wpctl","set-mute","@DEFAULT_AUDIO_SINK@","toggle"])}
            QuickControl {objectName:"controlPower";caption:"Power";symbol:"power";label:"Power menu";onClicked:root.showSettings=true}
        }
    }
    TapHandler {acceptedButtons:Qt.RightButton;onTapped:panelMenu.popup()}
    AuroraMenu {
        id:panelMenu
        AuroraMenuItem {iconName:"settings";text:"Settings";onTriggered:root.open("settings")}
        AuroraMenuItem {iconName:"workflow";text:root.showTools?"Hide tools":"More controls";onTriggered:root.showTools=!root.showTools}
        AuroraMenuItem {iconName:"power";text:"Power";onTriggered:root.showSettings=true}
        AuroraMenuItem {iconName:"lock";text:"Lock";onTriggered:root.performPower("lock")}
        AuroraMenuItem {iconName:"close";keyHint:"Esc";text:"Close";onTriggered:root.close()}
    }
    ScrollView {
        id: powerScroll
        visible: root.showSettings
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth
        ScrollBar.vertical: MenuScrollBar {}
        ColumnLayout {
            id: powerView
            width: powerScroll.availableWidth
            spacing: 16
            PowerActions {
                id: powerControls
                objectName: "controlPowerActions"
                Layout.fillWidth: true
                busy: powerAction.running
                error: root.actionError
                onActionRequested: action => root.performPower(action)
            }
            NavigationRow {
                objectName: "powerSettings"
                Layout.fillWidth: true
                title: "Power & locking settings"
                iconName: "settings"
                onClicked: root.open("settings", "power")
            }
        }
    }
    Process { id: micToggle; command: ["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"]; onExited: (code, status) => { root.actionError = code === 0 ? "" : "Could not change microphone mute."; if (!reader.running) reader.running = true; } }
    Process { id:powerAction;onExited:(code,status)=>{root.actionError=code===0?"":"Power action could not be completed.";} }
    Process {
        id: barRecovery
        command: ["bash", Quickshell.env("HOME") + "/.config/hypr/scripts/restore-bar.sh"]
        onStarted: { root.recoveryMessage = ""; root.recoveryFailed = false; }
        onExited: (code, status) => { root.recoveryFailed = code !== 0; root.recoveryMessage = code === 0 ? "Bar restored" : "Could not restore the bar. Try again."; }
    }
    Process { id: quietToggle; command: ["bash", Quickshell.env("HOME") + "/.config/hypr/scripts/toggle-quiet-mode.sh"]; onStarted: root.actionError = ""; onExited: (code, status) => { root.quietChanging=false;root.actionError = code === 0 ? "" : "Could not change Do Not Disturb. Try again."; if (!reader.running) reader.running = true } }
}
