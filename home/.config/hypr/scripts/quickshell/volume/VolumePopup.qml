import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "../premium" as Premium
import "../"
Premium.Panel {
    activityPending: root.busy !== ""
    id: root
    title: "Sound"
    compactChrome: true
    showHeader: !embedded
    radius: theme.radiusPanel
    border.width: 1
    border.color: theme.panelOutline
    headerIcon: "sound"
    accentColor: theme.blue
    readonly property color cardColour: theme.cardHighlight
    readonly property color cardHoverColour: theme.surface1
    readonly property color wellColour: theme.cardHighlight
    component PillToggle: Button {
        id:pill
        required property string iconName
        required property string label
        property bool on:false
        Layout.fillWidth:true
        implicitHeight:Math.round(48*UiPreferences.densityFactor)
        hoverEnabled:true;focusPolicy:Qt.StrongFocus
        opacity:enabled?1:root.theme.disabledOpacity
        Keys.onReturnPressed:event=>{if(enabled)clicked();event.accepted=true}
        Keys.onEnterPressed:event=>{if(enabled)clicked();event.accepted=true}
        Accessible.name: label
        AuroraToolTip {visible:pill.hovered||pill.visualFocus;text:pill.label}
        contentItem: RowLayout {
            spacing: 8
            Item { Layout.fillWidth: true }
            AuroraIcon { iconName: pill.iconName; colored: false; Layout.preferredWidth: 20; Layout.preferredHeight: 20 }
            Text {
                text: pill.label
                color: pill.on ? root.theme.text : root.theme.red
                font.family: UiPreferences.fontFamily
                font.pixelSize: root.theme.typeBody
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
            Item { Layout.fillWidth: true }
        }
        background: Rectangle {
            radius: root.theme.radiusCard
            color: pill.down ? root.theme.surface2 : pill.hovered ? root.theme.surface1
                : pill.on ? root.theme.cardHighlight : Qt.tint(root.theme.cardHighlight, Qt.alpha(root.theme.red, 0.11))
            border.width: pill.visualFocus ? 2 : 1
            border.color: pill.visualFocus ? root.theme.focusRing : pill.on ? root.theme.cardOutline : Qt.alpha(root.theme.red, 0.4)
            Behavior on color { ColorAnimation { duration: root.theme.motionFast } }
        }
    }
    // Circular transport controls, matching the media popup's buttons.
    component TransportButton: Button {
        id:transport
        required property string iconName
        required property string label
        property bool accent:false
        readonly property int size:Math.round((accent?38:32)*UiPreferences.densityFactor)
        implicitWidth:size;implicitHeight:size
        padding:Math.round((accent?11:8)*UiPreferences.densityFactor)
        hoverEnabled:true;focusPolicy:Qt.StrongFocus;Accessible.name:label
        opacity:enabled?1:0.35
        scale:down?0.94:1
        Behavior on scale {NumberAnimation {duration:UiPreferences.reducedMotion?0:80}}
        AuroraToolTip {visible:transport.hovered||transport.visualFocus;text:transport.label}
        contentItem:Image {cache:false;source:Qt.resolvedUrl("../music/bar-icons/"+transport.iconName+".svg");fillMode:Image.PreserveAspectFit;sourceSize:Qt.size(48,48)}
        background:Rectangle {
            radius:8
            color:transport.hovered?root.theme.surface1:"transparent"
            border.width:transport.visualFocus?2:0
            border.color:root.theme.focusRing
            Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion?0:120}}
        }
    }

    TapHandler {acceptedButtons:Qt.RightButton;onTapped:soundMenu.popup()}
    AuroraMenu {
        id:soundMenu
        AuroraMenuItem {text:"Control Centre";onTriggered:root.open("controlcenter")}
        AuroraMenuItem {text:"Audio effects";onTriggered:root.open("musiceffects")}
        AuroraMenuItem {text:"Settings";onTriggered:root.open("settings")}
        AuroraMenuItem {text:"Close";onTriggered:root.close()}
    }
    property int tab: 0
    property string expandedDevice: ""
    property bool showOutputPreferences: false
    readonly property string currentQuery: soundSearch.text
    readonly property var outputs: AudioService.outputs
    readonly property var inputs: AudioService.inputs
    readonly property var apps: AudioService.apps
    readonly property bool loaded: AudioService.loaded
    readonly property var masterOutput: outputs.find(d => d.is_default) || null
    readonly property var masterInput: inputs.find(d => d.is_default) || null
    readonly property bool masterMuted: masterOutput ? masterOutput.mute : false
    readonly property bool micMuted: masterInput ? masterInput.mute : false
    readonly property var allDevices: tab === 0 ? outputs : tab === 1 ? inputs : apps
    readonly property string nodeType: tab === 0 ? "sink" : tab === 1 ? "source" : "sink-input"
    readonly property var devices: allDevices.filter(device => {
        let terms = currentQuery.trim().toLowerCase().split(/\s+/).filter(Boolean);
        let name = (displayName(device)+" "+(device.description||"")+" "+(device.name||"")).toLowerCase();
        return terms.every(term => name.includes(term));
    }).slice().sort((a,b) => Number(b.is_default)-Number(a.is_default) || Number(/^(Speakers|Headset|Earbuds) ·/.test(b.description))-Number(/^(Speakers|Headset|Earbuds) ·/.test(a.description)) || displayName(a).localeCompare(displayName(b)))
    property string error: AudioService.error
    property string busy: ""
    property bool dragging: false
    property var pendingVolume: null
    property var settlingVolume: null
    property real microphoneLevel: 0
    property bool levelAvailable: false
    readonly property string scripts: Quickshell.env("HOME")+"/.config/hypr/scripts/quickshell/volume/"
    function deviceKey(device, type) { let kind=type || nodeType;return kind+":"+(kind==="sink-input"?device.id+":"+device.name:device.name || device.id); }
    function displayName(device) {
        if (!device) return "";
        let text = String(device.description || device.name || "Audio device").replace(/^(Speakers|Headset|Earbuds)\s*·\s*/, "");
        if (/High Definition Audio Controller.*HDMI/i.test(text)) {
            let displays = outputs.filter(d => /High Definition Audio Controller.*HDMI/i.test(d.description || ""));
            return "HDMI audio"+(displays.length > 1 ? " · "+(displays.findIndex(d => d.name===device.name)+1) : "");
        }
        return text.replace(/ Analog Stereo$/, "").replace(/ Digital Stereo \(.*\)$/, "");
    }
    function deviceDetail(device) {
        if (busy === deviceKey(device)) return "Applying…";
        if (device.is_default) return tab === 0 ? "Selected output" : "Selected microphone";
        if (tab === 2) return device.mute ? "Muted" : "Playing audio";
        let text=String(device.description || "");
        return /HDMI/i.test(text) ? "Display connection" : /^Headset|^Earbuds/i.test(text) ? "Headphones" : /^Speakers/i.test(text) ? "Speakers" : tab===1 ? "Microphone" : "Audio output";
    }
    function commandFor(action, device, value, type) {
        let targetType=type || nodeType;
        // Stable device names prevent a recycled numeric ID targeting another device.
        return ["bash",scripts+"audio_control.sh",action,targetType,targetType==="sink-input"?String(device.id):device.name,String(value===undefined?"":value)];
    }
    function run(action, device, value, type) {
        if (operation.running || !device || !AudioService.available) return;
        let targetType=type || nodeType;
        let collection=targetType==="sink"?outputs:targetType==="source"?inputs:apps;
        if (!collection.some(d => targetType==="sink-input" ? d.id===device.id && d.name===device.name : d.name===device.name)) {
            error="This device is no longer connected."; return;
        }
        busy=deviceKey(device,targetType);error="";
        operation.command=commandFor(action,device,value,targetType);operation.running=true;
    }
    function runMaster(action,value) {run(action,masterOutput,value,"sink");}
    function toggleMicrophone() {run("toggle-mute",masterInput,undefined,"source");}
    function refresh() {AudioService.refresh();}
    ListModel {id:deviceModel;dynamicRoles:true}
    function syncDevices() {
        if(!deviceModel)return;
        for(let i=0;i<devices.length;i++) {
            let key=deviceKey(devices[i]),found=-1;
            for(let j=i;j<deviceModel.count;j++)if(deviceKey(deviceModel.get(j).entry)===key){found=j;break;}
            if(found<0)deviceModel.insert(i,{entry:devices[i]});
            else {if(found!==i)deviceModel.move(found,i,1);deviceModel.set(i,{entry:devices[i]});}
        }
        if(deviceModel.count>devices.length)deviceModel.remove(devices.length,deviceModel.count-devices.length);
        if(settlingVolume) {
            let c=settlingVolume,items=c.type==="sink"?outputs:c.type==="source"?inputs:apps;
            if(items.some(d=>deviceKey(d,c.type)===deviceKey(c.device,c.type)&&Math.abs(d.volume-c.value)<1))settlingVolume=null;
        }
    }
    onDevicesChanged:syncDevices()
    Timer {id:settleTimeout;interval:1800;onTriggered:root.settlingVolume=null}
    function queueVolume(device,type,value) {
        if (!device) return;
        pendingVolume={device:{id:device.id,name:device.name},type:type,value:Math.round(value)};
        commitVolume.restart();
    }
    function cancelVolume() {commitVolume.stop();pendingVolume=null;settlingVolume=null;dragging=false;}
    onTabChanged: {cancelVolume();expandedDevice="";soundSearch.clear();Qt.callLater(()=>list.positionViewAtBeginning());}
    onVisibleChanged: if (!visible) {cancelVolume();expandedDevice="";}
    Shortcut {sequence:"Ctrl+F";enabled:root.visible;onActivated:{soundSearch.forceActiveFocus();soundSearch.selectAll();}}
    Shortcut {sequence:"Ctrl+Tab";enabled:root.visible;onActivated:root.tab=(root.tab+1)%3}
    Component.onCompleted:{syncDevices();if(!loaded)refresh();}
    Connections {target:AudioService;function onErrorChanged(){if(AudioService.error)root.error=AudioService.error;}}
    Timer {
        id:commitVolume;interval:140
        onTriggered: {
            if(root.dragging || operation.running){restart();return;}
            let change=root.pendingVolume;root.pendingVolume=null;
            if(change){root.settlingVolume=change;settleTimeout.restart();root.run("set-volume",change.device,change.value,change.type);}
        }
    }
    Process {
        id:operation
        onExited:(code,status)=>{root.busy="";if(code!==0){root.settlingVolume=null;root.error="That change could not be applied. Please try again.";}root.refresh();}
    }
    Process {
        id:levelReader
        command:["python3",Quickshell.env("HOME")+"/.config/hypr/scripts/desktop-settings.py","level"]
        stdout:StdioCollector {onStreamFinished:{try{let d=JSON.parse(text);root.microphoneLevel=d.level||0;root.levelAvailable=!!d.available;}catch(_){root.levelAvailable=false;}}}
    }
    Timer {interval:350;repeat:true;running:root.visible&&root.tab===1&&!!root.masterInput&&!root.micMuted;triggeredOnStart:true;onTriggered:if(!levelReader.running)levelReader.running=true}



    ColumnLayout {
        anchors.fill: parent
        spacing: mediaCard.visible || height < 510 ? 6 : 10

        RowLayout {
            visible: !mediaCard.visible || parent.height >= 510
            Layout.fillWidth:true;spacing:10
            Text {Layout.fillWidth:true;textFormat:Text.PlainText;elide:Text.ElideRight;color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeSection;font.weight:Font.DemiBold;text:root.masterOutput?root.displayName(root.masterOutput):root.loaded?"No output connected":"Loading output…"}
            Text {textFormat:Text.PlainText;color:root.masterMuted?root.accentColor:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail;text:root.masterMuted?"Muted":"Output"}
        }

        Rectangle {
            Layout.fillWidth:true;implicitHeight:root.theme.buttonHeight+4;radius:root.theme.radiusControl+4;color:root.wellColour
            RowLayout {
                anchors.fill:parent;anchors.margins:2;spacing:2
                Repeater {id:soundTabs;model:["Output","Microphone","Apps"]
                    Premium.PanelButton {
                        required property int index;required property string modelData
                        objectName:"soundTab"+index;Layout.fillWidth:true;Layout.preferredWidth:1
                        label:modelData;leftPadding:4;rightPadding:4;uiScale:0.9;quiet:true;selected:root.tab===index
                        Accessible.role:Accessible.PageTab;Accessible.name:modelData;Accessible.description:selected?"Selected":""
                        onClicked:root.tab=index
                        Keys.onRightPressed:{root.tab=(index+1)%3;soundTabs.itemAt(root.tab).forceActiveFocus(Qt.TabFocusReason)}
                        Keys.onLeftPressed:{root.tab=(index+2)%3;soundTabs.itemAt(root.tab).forceActiveFocus(Qt.TabFocusReason)}
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth:true;spacing:10
            AuroraTextField {id:soundSearch;objectName:"soundSearch";Layout.fillWidth:true;placeholderText:root.tab===2?"Find an app…":"Find a sound device…";Accessible.name:root.tab===2?"Search sound applications":"Search sound devices";onTextChanged:Qt.callLater(()=>list.positionViewAtBeginning())}
            Premium.PanelButton {objectName:"clearSoundSearch";visible:soundSearch.text!=="";label:"Clear";quiet:true;onClicked:{soundSearch.clear();soundSearch.forceActiveFocus();}}
        }
        RowLayout {
            visible: !mediaCard.visible && !root.error && parent.height >= 510
            Layout.fillWidth:true
            Text {textFormat:Text.PlainText;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;Layout.fillWidth:true;text:!root.loaded?(root.error?"Sound unavailable":"Loading devices…"):(root.tab===0?"Speakers and headphones":root.tab===1?"Microphones":"Apps playing sound")+" · "+root.devices.length+(root.currentQuery.trim()?" of "+root.allDevices.length:"");font.pixelSize:root.theme.typeDetail;color:root.theme.subtext0}
        }
        RowLayout {
            visible:root.error!=="";Layout.fillWidth:true;spacing:8
            Premium.PanelNotice {objectName:"soundError";Layout.fillWidth:true;text:root.error;error:true}
            Premium.PanelButton {label:"Retry";enabled:!operation.running;onClicked:{root.error="";root.refresh();}}
        }
        ListView {
            id:list;objectName:"soundDeviceList"
            Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumHeight:0
            clip:true;spacing:6;model:deviceModel
            ScrollBar.vertical:MenuScrollBar {}
            delegate:Rectangle {
                id:card
                required property var entry
                readonly property var modelData:entry
                required property int index
                readonly property string key:root.deviceKey(modelData)
                readonly property bool expanded:root.expandedDevice===key
                objectName:"soundDevice"+index
                width:Math.max(0,list.width-12);height:cardContent.implicitHeight+8
                radius:12
                color:modelData.is_default?root.theme.selection:root.cardColour
                border.width:1;border.color:modelData.is_default?root.theme.focusRing:"transparent"
                ColumnLayout {
                    id:cardContent;x:4;y:4;width:parent.width-8;spacing:0
                    RowLayout {
                        Layout.fillWidth:true;spacing:4
                        Button {
                            id:selectButton;objectName:"selectSoundDevice"+card.index
                            Layout.fillWidth:true;implicitHeight:Math.max(44,deviceLabels.implicitHeight+12)
                            padding:8;hoverEnabled:true;focusPolicy:Qt.StrongFocus
                            enabled:AudioService.available&&!operation.running&&!root.dragging
                            Accessible.name:root.displayName(card.modelData)+", "+root.deviceDetail(card.modelData)
                            onClicked:{if(root.tab===2)root.expandedDevice=card.expanded?"":card.key;else if(!card.modelData.is_default)root.run("set-default",card.modelData);}
                            Keys.onReturnPressed:if(enabled)clicked()
                            Keys.onEnterPressed:if(enabled)clicked()
                            contentItem:RowLayout {
                                spacing:12
                                AuroraIcon {iconName:/HDMI/i.test(card.modelData.description)?"displays":"sound";colored:false;Layout.preferredWidth:22;Layout.preferredHeight:22}
                                ColumnLayout {id:deviceLabels;Layout.fillWidth:true;Layout.minimumWidth:0;spacing:2
                                    Text {textFormat:Text.PlainText;color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeBody;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;elide:Text.ElideRight;Layout.fillWidth:true;Layout.minimumWidth:0;text:root.displayName(card.modelData);font.weight:Font.Medium}
                                    Text {textFormat:Text.PlainText;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;Layout.fillWidth:true;visible:root.busy===card.key || (root.tab===2&&card.modelData.mute);text:root.deviceDetail(card.modelData);font.pixelSize:root.theme.typeDetail;color:card.modelData.is_default?root.theme.blue:root.theme.subtext0}
                                }
                                // Reserve the same space on every selectable device row.
                                Text {
                                    visible: root.tab !== 2
                                    opacity: card.modelData.is_default ? 1 : 0
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22
                                    Layout.minimumHeight: 0
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    text: "✓"
                                    color: root.theme.blue
                                    font.family: UiPreferences.fontFamily
                                    font.pixelSize: UiPreferences.fontSize(18)
                                    Accessible.ignored: true
                                }
                            }
                            background:Rectangle {radius:root.theme.radiusControl;color:root.theme.controlSurface(selectButton.down,selectButton.hovered,false,true);border.width:selectButton.visualFocus?2:0;border.color:root.theme.focusRing;Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion?0:root.theme.motionFast}}}
                        }
                        Premium.DisclosureButton {objectName:"soundDetails"+card.index;label:"Details";section:root.displayName(card.modelData);expanded:card.expanded;enabled:!root.dragging;onClicked:root.expandedDevice=card.expanded?"":card.key}
                    }
                    Premium.DisclosureContent {
                        Layout.fillWidth:true;expanded:card.expanded
                        ColumnLayout {
                            Layout.fillWidth:true;Layout.margins:12;spacing:8
                            Text {textFormat:Text.PlainText;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;visible:card.modelData.description!==root.displayName(card.modelData);Layout.fillWidth:true;text:card.modelData.description;font.pixelSize:root.theme.typeDetail;color:root.theme.subtext0}
                            RowLayout {
                                Layout.fillWidth:true;spacing:12
                                AuroraSlider {
                                    wideTrack: true
                                    property var device
                                    property string targetType
                                    property var dragDevice: null
                                    implicitHeight:28;from:0;to:100;stepSize:1;wheelEnabled:false
                                    accentColor:device&&device.mute?root.theme.subtext0:root.theme.blue
                                    enabled:!!device&&AudioService.available&&!operation.running
                                    Accessible.name:root.displayName(device)+(targetType==="source"?" microphone level":" volume")
                                    // Keep the user's position while an external service update arrives.
                                    Binding {target:deviceSlider;property:"value";value:root.settlingVolume&&deviceSlider.device&&root.deviceKey(root.settlingVolume.device,root.settlingVolume.type)===root.deviceKey(deviceSlider.device,deviceSlider.targetType)?root.settlingVolume.value:deviceSlider.device?deviceSlider.device.volume:0;when:!deviceSlider.pressed&&!root.pendingVolume;restoreMode:Binding.RestoreNone}
                                    onPressedChanged:{
                                        if(pressed){dragDevice=device?{id:device.id,name:device.name}:null;root.dragging=true;}
                                        else{root.dragging=false;dragDevice=null;if(root.pendingVolume)commitVolume.restart();}
                                    }
                                    onMoved:root.queueVolume(dragDevice||device,targetType,value)
                                    Component.onDestruction:if(pressed)root.cancelVolume()

                                    id:deviceSlider;objectName:"deviceVolume"+card.index;Layout.fillWidth:true;device:card.modelData;targetType:root.nodeType}
                                Text {textFormat:Text.PlainText;color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeBody;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;Layout.preferredWidth:52;text:Math.round(deviceSlider.value)+"%";horizontalAlignment:Text.AlignRight}
                                Premium.PanelButton {label:card.modelData.mute?"Unmute":"Mute";selected:card.modelData.mute;enabled:AudioService.available&&!operation.running&&!root.dragging;onClicked:root.run("toggle-mute",card.modelData)}
                            }
                            RowLayout {
                                visible:root.tab===0;Layout.fillWidth:true;spacing:8
                                Premium.PanelButton {objectName:"preferSoundDevice"+card.index;Layout.fillWidth:true;label:AudioService.preferences.preferredOutput===card.modelData.name?"Preferred output":"Remember as preferred";quiet:true;enabled:AudioService.available&&AudioService.preferences.preferredOutput!==card.modelData.name;onClicked:AudioService.setPreference("prefer",card.modelData.name)}
                                Premium.PanelButton {objectName:"fallbackSoundDevice"+card.index;Layout.fillWidth:true;label:AudioService.preferences.fallbackOutput===card.modelData.name?"Fallback output":"Use as fallback";quiet:true;enabled:AudioService.available&&AudioService.preferences.fallbackOutput!==card.modelData.name;onClicked:AudioService.setPreference("fallback",card.modelData.name)}
                            }
                        }
                    }
                }
            }
            footer: ColumnLayout {
                width: list.width
                spacing: 4
                Text {
                    visible: root.loaded && list.count === 0 && !root.error
                    Layout.fillWidth: true
                    Layout.margins: 8
                    text: root.currentQuery.trim() ? "No matching " + (root.tab === 2 ? "apps" : "devices") + ". Try another name or clear the search."
                        : root.tab === 2 ? "Apps appear here when they play sound." : "No devices connected."
                    font.family: UiPreferences.fontFamily
                    font.pixelSize: root.theme.typeBody
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    color: root.theme.subtext0
                }
                Premium.DisclosureButton {
                    visible: root.tab === 0
                    objectName: "soundPreferences"
                    label: "Reconnect preferences"
                    section: label
                    expanded: root.showOutputPreferences
                    onClicked: root.showOutputPreferences = !root.showOutputPreferences
                }
                Premium.DisclosureContent {
                    Layout.fillWidth: true
                    expanded: root.tab === 0 && root.showOutputPreferences
                    onImplicitHeightChanged:if(expanded)Qt.callLater(()=>list.positionViewAtEnd())
                    Premium.PanelCheckBox {Layout.fillWidth:true;text:"Use preferred output when it reconnects";checked:AudioService.preferences.automatic;enabled:!!AudioService.preferences.preferredOutput;onToggled:AudioService.setPreference("automatic",checked?"on":"off")}
                    Text {textFormat:Text.PlainText;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;Layout.fillWidth:true;text:AudioService.preferences.preferredDescription?"Preferred: "+AudioService.preferences.preferredDescription+(AudioService.preferences.fallbackDescription?" · Fallback: "+AudioService.preferences.fallbackDescription:""):"Open a device’s Details to choose a preferred or fallback output.";font.pixelSize:root.theme.typeDetail;color:root.theme.subtext0}
                    Premium.PanelButton {visible:!!AudioService.preferences.preferredOutput;label:"Reset output preferences";quiet:true;onClicked:AudioService.setPreference("forget","")}
                }
            }
        }

        Rectangle {
            id:mediaCard;visible:MediaService.hasPlayback
            Layout.fillWidth:true;implicitHeight:64;radius:14;color:root.theme.cardHighlight;clip:true
            Image {anchors.fill:parent;source:MediaService.art;fillMode:Image.PreserveAspectCrop;opacity:0.3;visible:status===Image.Ready;layer.enabled:true;layer.effect:MultiEffect {blurEnabled:true;blurMax:32;blur:1.0}}
            RowLayout {
                anchors.fill:parent;anchors.margins:10;spacing:10
                Rectangle {Layout.preferredWidth:44;Layout.preferredHeight:44;radius:8;color:root.theme.iconWell;clip:true
                    Image {id:mediaArt;anchors.fill:parent;source:MediaService.art;fillMode:Image.PreserveAspectCrop}
                    Text {anchors.centerIn:parent;visible:mediaArt.status!==Image.Ready;text:"♫";font.pixelSize:28;color:root.theme.subtext0}
                }
                ColumnLayout {
                    Layout.fillWidth:true;Layout.minimumWidth:0;spacing:2
                    Text {Layout.fillWidth:true;text:MediaService.player?(MediaService.player.trackTitle||"Untitled track"):"Nothing playing";textFormat:Text.PlainText;elide:Text.ElideRight;font.family:UiPreferences.fontFamily;font.pixelSize:16;font.weight:Font.DemiBold;color:root.theme.text}
                    Text {Layout.fillWidth:true;text:MediaService.player?(MediaService.player.trackArtist||MediaService.player.identity):"Spotify";textFormat:Text.PlainText;elide:Text.ElideRight;font.family:UiPreferences.fontFamily;font.pixelSize:12;color:root.theme.subtext0}
                }
                RowLayout {spacing:4
                    TransportButton {objectName:"soundPrevious";iconName:"previous";label:"Previous track";enabled:!!MediaService.player&&MediaService.player.canGoPrevious;onClicked:MediaService.player.previous()}
                    TransportButton {objectName:"soundPlayPause";iconName:MediaService.player&&MediaService.player.isPlaying?"pause":"play";label:MediaService.player&&MediaService.player.isPlaying?"Pause":"Play";enabled:!!MediaService.player&&MediaService.player.canTogglePlaying;onClicked:MediaService.player.togglePlaying()}
                    TransportButton {objectName:"soundNext";iconName:"next";label:"Next track";enabled:!!MediaService.player&&MediaService.player.canGoNext;onClicked:MediaService.player.next()}
                }
            }
        }

        // Output and microphone levels: icon, slider, reading.
        Rectangle {
            Layout.fillWidth:true;implicitHeight:levels.implicitHeight+8
            radius:10;color:"transparent";border.width:0;border.color:root.theme.cardOutline
            ColumnLayout {
                id:levels;x:0;y:4;width:parent.width;spacing:4
                RowLayout {
                    Layout.fillWidth:true;spacing:12
                    AuroraIcon {iconName:root.masterMuted?"quiet":"sound";colored:false;Layout.preferredWidth:20;Layout.preferredHeight:20}
                    AuroraSlider {
                        wideTrack: true
                        property var device
                        property string targetType
                        property var dragDevice: null
                        implicitHeight:28;from:0;to:100;stepSize:1;wheelEnabled:false
                        accentColor:device&&device.mute?root.theme.subtext0:root.accentColor
                        enabled:!!device&&AudioService.available&&!operation.running
                        Accessible.name:root.displayName(device)+(targetType==="source"?" microphone level":" volume")
                        // Keep the user's position while an external service update arrives.
                        Binding {target:masterSlider;property:"value";value:root.settlingVolume&&masterSlider.device&&root.deviceKey(root.settlingVolume.device,root.settlingVolume.type)===root.deviceKey(masterSlider.device,masterSlider.targetType)?root.settlingVolume.value:masterSlider.device?masterSlider.device.volume:0;when:!masterSlider.pressed&&!root.pendingVolume;restoreMode:Binding.RestoreNone}
                        onPressedChanged:{
                            if(pressed){dragDevice=device?{id:device.id,name:device.name}:null;root.dragging=true;}
                            else{root.dragging=false;dragDevice=null;if(root.pendingVolume)commitVolume.restart();}
                        }
                        onMoved:root.queueVolume(dragDevice||device,targetType,value)
                        Component.onDestruction:if(pressed)root.cancelVolume()
                        id:masterSlider;objectName:"masterVolume";Layout.fillWidth:true;device:root.masterOutput;targetType:"sink"
                    }
                    Text {textFormat:Text.PlainText;color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody;font.weight:Font.DemiBold;Layout.preferredWidth:46;horizontalAlignment:Text.AlignRight;text:Math.round(masterSlider.value)+"%"}
                }
                RowLayout {
                    visible:!!root.masterInput;Layout.fillWidth:true;spacing:12
                    AuroraIcon {iconName:root.micMuted?"microphone-muted":"microphone";colored:false;Layout.preferredWidth:20;Layout.preferredHeight:20}
                    AuroraSlider {
                        wideTrack: true
                        property var device
                        property string targetType
                        property var dragDevice: null
                        implicitHeight:28;from:0;to:100;stepSize:1;wheelEnabled:false
                        accentColor:device&&device.mute?root.theme.subtext0:root.accentColor
                        enabled:!!device&&AudioService.available&&!operation.running
                        Accessible.name:root.displayName(device)+(targetType==="source"?" microphone level":" volume")
                        // Keep the user's position while an external service update arrives.
                        Binding {target:micSlider;property:"value";value:root.settlingVolume&&micSlider.device&&root.deviceKey(root.settlingVolume.device,root.settlingVolume.type)===root.deviceKey(micSlider.device,micSlider.targetType)?root.settlingVolume.value:micSlider.device?micSlider.device.volume:0;when:!micSlider.pressed&&!root.pendingVolume;restoreMode:Binding.RestoreNone}
                        onPressedChanged:{
                            if(pressed){dragDevice=device?{id:device.id,name:device.name}:null;root.dragging=true;}
                            else{root.dragging=false;dragDevice=null;if(root.pendingVolume)commitVolume.restart();}
                        }
                        onMoved:root.queueVolume(dragDevice||device,targetType,value)
                        Component.onDestruction:if(pressed)root.cancelVolume()
                        id:micSlider;objectName:"microphoneVolume";Layout.fillWidth:true;device:root.masterInput;targetType:"source"
                    }
                    Text {textFormat:Text.PlainText;color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody;font.weight:Font.DemiBold;Layout.preferredWidth:46;horizontalAlignment:Text.AlignRight;text:Math.round(micSlider.value)+"%"}
                }
                Text {visible:!root.masterInput&&root.loaded;Layout.fillWidth:true;textFormat:Text.PlainText;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail;color:root.theme.subtext0;text:"No microphone connected"}
                RowLayout {
                    visible:root.tab===1&&!!root.masterInput;Layout.fillWidth:true;spacing:12
                    Text {textFormat:Text.PlainText;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail;color:root.theme.subtext0;text:root.micMuted?"Muted":root.levelAvailable?"Input level":"Listening…"}
                    ProgressBar {
                        id: inputMeter
                        Layout.fillWidth: true
                        padding: 0
                        value: root.micMuted ? 0 : root.microphoneLevel
                        Accessible.name: "Microphone input level"
                        background: Rectangle { implicitHeight: 6; radius: 3; color: root.theme.surface1 }
                        contentItem: Item {
                            implicitHeight: 6
                            Rectangle {
                                width: parent.width * inputMeter.visualPosition
                                height: parent.height
                                radius: 3
                                color: root.accentColor
                            }
                        }
                    }
                }
            }
        }

        // The two sound states worth reaching in a single click.
        RowLayout {
            Layout.fillWidth:true;spacing:8
            PillToggle {
                objectName:"masterMute"
                iconName:root.masterMuted?"quiet":"sound";label:root.masterMuted?"Muted":"Sound on";on:!root.masterMuted
                enabled:!!root.masterOutput&&AudioService.available&&!operation.running&&!root.dragging
                Accessible.name:root.masterMuted?"Unmute output":"Mute output"
                onClicked:root.runMaster("toggle-mute")
            }
            PillToggle {
                objectName:"microphoneMute"
                iconName:root.micMuted?"microphone-muted":"microphone";label:root.micMuted?"Mic muted":"Mic on";on:!root.micMuted
                enabled:!!root.masterInput&&AudioService.available&&!operation.running&&!root.dragging
                Accessible.name:root.micMuted?"Unmute microphone":"Mute microphone"
                onClicked:root.toggleMicrophone()
            }
        }
    }
}
