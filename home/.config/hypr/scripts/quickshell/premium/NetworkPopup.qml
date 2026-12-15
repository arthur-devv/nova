import QtQuick
import "../"
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
Panel {
    activityPending: (!root.loaded && !root.failed) || root.busy || scan.running
    id: root
    headerIcon:activeMode==="bt"?"bluetooth":activeMode==="eth"?"ethernet":"network"
    accentColor:theme.blue
    property string activeMode:"wifi"
    property string initialMode:""
    // The panel argument (nova panel open network bt) selects the first tab.
    onInitialModeChanged:{var m={bt:"bt",bluetooth:"bt",wifi:"wifi",eth:"eth",ethernet:"eth"}[initialMode];if(m)activeMode=m}
    property var state:({present:false,power:"off",connected:null})
    property bool loaded:false
    property string message:""
    property bool failed:false
    property string busyId:""
    property string busyLabel:""
    property string operationMode:""
    property bool settling:false
    property int stateEpoch:0
    property bool refreshPending:false
    property string errorId:""
    property string errorMessage:""
    property var pendingNetwork:null
    readonly property bool busy:operationProcess.running||settling
    readonly property string scripts:Quickshell.env("HOME")+"/.config/hypr/scripts/quickshell/network/"
    readonly property var connected:activeMode==="bt"?(state.connected||[]):state.connected?[state.connected]:[]
    readonly property var available:activeMode==="bt"?(state.devices||[]):activeMode==="wifi"?(state.networks||[]):state.present&&state.device&&!state.connected?[{id:state.device,device:state.device,name:"Wired connection",connectionState:state.connectionState||"disconnected",carrier:state.carrier}]:[]
    readonly property bool errorInRow:errorId!==""&&connected.concat(available).some(d=>d.id===errorId)
    readonly property string statusLabel:busyId==="__power__"&&busy?busyLabel:failed?"Status unavailable":!loaded?"Loading…":!state.present?"No adapter detected":activeMode!=="eth"&&state.power!=="on"?"Off":state.connectionState==="connecting"?"Connecting…":connected.length?(activeMode==="bt"?connected.length+" connected":"Connected"):"Not connected"
    title:activeMode==="bt"?"Bluetooth":activeMode==="eth"?"Ethernet":"Wi-Fi"
    subtitle:""
    function refresh() {
        if(operationProcess.running)return;
        if(reader.running){refreshPending=true;return;}
        refreshPending=false;reader.requestedMode=activeMode;reader.requestedEpoch=stateEpoch;reader.running=true;
    }
    function clearBusy(){settling=false;busyId="";busyLabel="";}
    function applyState(data,mode,epoch){
        if(mode!==activeMode||epoch!==stateEpoch)return false;
        if(data.error){readFailed(mode,epoch,data.error);return false;}
        state=data;loaded=true;failed=false;message="";
        if(settling)clearBusy();
        return true;
    }
    function readFailed(mode,epoch,error){
        if(mode!==activeMode||epoch!==stateEpoch)return;
        failed=true;message=error||"Could not update devices. Try again.";
        if(settling)clearBusy();
    }
    onActiveModeChanged:{stateEpoch++;loaded=false;state=({present:false,power:"off",connected:null});pendingNetwork=null;message="";failed=false;errorId="";errorMessage="";Qt.callLater(()=>{passwordInput.clear();root.refresh();});}
    onVisibleChanged:if(!visible){pendingNetwork=null;passwordInput.clear();}
    Component.onCompleted:refresh()
    function run(command,label,id){
        if(busy||scan.running)return;
        stateEpoch++;busyId=id||"__power__";busyLabel=label;operationMode=activeMode;
        message="";failed=false;errorId="";errorMessage="";
        operationProcess.command=command;operationProcess.running=true;
    }
    function operationFinished(code){
        stateEpoch++;
        if(operationMode!==activeMode){clearBusy();refresh();return;}
        if(code===0)settling=true;
        else {
            let text=busyLabel==="Pairing…"?"Could not pair. Put the device in pairing mode and try again.":busyLabel==="Connecting…"?"Could not connect. Check the "+(activeMode==="bt"?"device":"network")+" and try again.":busyLabel==="Disconnecting…"?"Could not disconnect. Try again.":"Could not change power. Try again.";
            errorId=busyId;errorMessage=text;
            clearBusy();
        }
        refresh();
    }
    function connectDevice(device,password){
        if(!device||busy||scan.running)return;
        if(activeMode==="wifi"){
            let args=["nmcli","--wait","25","device","wifi","connect",device.ssid];
            if(password)args=args.concat(["password",password]);
            run(args,"Connecting…",device.id);
        }else if(activeMode==="eth")run(["nmcli","--wait","25","device","connect",device.device||device.id],"Connecting…",device.id);
        else run(["python3",scripts+"bluetooth_state.py",device.action==="Pair"?"--pair-connect":"--connect",device.mac],device.action==="Pair"?"Pairing…":"Connecting…",device.id);
        pendingNetwork=null;
    }
    Process {
        id:reader
        command:root.activeMode==="wifi"?["python3",root.scripts+"wifi_state.py"]:["python3",root.scripts+(root.activeMode==="bt"?"bluetooth_state.py":"ethernet_state.py")].concat(root.activeMode==="bt"?["--status"]:[])
        property string requestedMode:""
        property int requestedEpoch:0
        onExited:(code,status)=>{
            if(code!==0)root.readFailed(requestedMode,requestedEpoch,"");
            if(root.refreshPending||requestedMode!==root.activeMode||requestedEpoch!==root.stateEpoch)Qt.callLater(root.refresh);
        }
        stdout:StdioCollector {onStreamFinished:{try{root.applyState(JSON.parse(text),reader.requestedMode,reader.requestedEpoch);}catch(e){root.readFailed(reader.requestedMode,reader.requestedEpoch,"");}}}
    }
    Process {id:operationProcess;objectName:"networkOperation";onExited:(code,status)=>root.operationFinished(code)}
    Process {
        id:scan;objectName:"networkDiscovery"
        property string requestedMode:""
        command:root.activeMode==="wifi"?["nmcli","--wait","10","device","wifi","rescan"]:["bluetoothctl","--timeout","8","scan","on"]
        onStarted:{requestedMode=root.activeMode;root.message="";root.errorId="";root.errorMessage="";}
        onExited:(code,status)=>{if(requestedMode===root.activeMode&&code!==0){root.errorId="__scan__";root.errorMessage="Search failed. Check the adapter and try again.";}root.refresh();}
    }
    Timer {interval:3000;running:root.visible;repeat:true;onTriggered:root.refresh()}
    ColumnLayout {
        anchors.fill:parent;spacing:10
        Rectangle {
            visible: !root.embedded
            Layout.fillWidth: true
            implicitHeight: root.theme.buttonHeight + 4
            radius: root.theme.radiusControl + 4
            color: root.theme.cardHighlight
            RowLayout {
                anchors.fill: parent; anchors.margins: 3; spacing: 2
                Repeater {
                    model: [{label:"Wi-Fi",mode:"wifi"}, {label:"Bluetooth",mode:"bt"}, {label:"Ethernet",mode:"eth"}]
                    PanelButton {
                        required property var modelData
                        objectName: "networkTab-" + modelData.mode
                        Layout.fillWidth: true; Layout.preferredWidth: 1
                        leftPadding: 4; rightPadding: 4
                        quiet: true
                        label: modelData.label
                        selected: root.activeMode === modelData.mode
                        enabled: !root.busy && !scan.running
                        onClicked: root.activeMode = modelData.mode
                    }
                }
            }
        }
        RowLayout {
            visible:!root.loaded||root.state.present||root.failed;Layout.fillWidth:true;spacing:8
            Text {objectName:"networkStatus";Layout.fillWidth:true;Layout.minimumWidth:0;text:root.statusLabel;wrapMode:Text.Wrap;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail}
            PanelButton {objectName:"networkScan";visible:root.activeMode!=="eth"&&root.state.present&&root.state.power==="on";quiet:true;Accessible.name:root.activeMode==="bt"?"Search for Bluetooth devices":"Search for Wi-Fi networks";label:scan.running?"Searching…":"Scan";enabled:!scan.running&&!root.busy;onClicked:{root.refresh();scan.running=true;}}
            PanelButton {objectName:"networkPower";visible:root.state.present&&root.activeMode!=="eth";label:root.state.power==="on"?"Turn off":"Turn on";enabled:!root.busy&&!scan.running;onClicked:root.run(root.activeMode==="wifi"?["nmcli","radio","wifi",root.state.power==="on"?"off":"on"]:["bluetoothctl","power",root.state.power==="on"?"off":"on"],root.state.power==="on"?"Turning off…":"Turning on…","")}
        }
        Text {objectName:"networkError";Layout.fillWidth:true;visible:text!=="";text:root.message||(!root.errorInRow?root.errorMessage:"");textFormat:Text.PlainText;wrapMode:Text.Wrap;color:root.theme.red;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail}
        Rectangle {
            Layout.fillWidth:true;visible:root.pendingNetwork!==null;Layout.preferredHeight:passwordColumn.implicitHeight+24;radius:root.theme.radiusCard;color:root.theme.surface0;border.width:1;border.color:root.theme.outline
            ColumnLayout {id:passwordColumn;anchors.left:parent.left;anchors.right:parent.right;anchors.top:parent.top;anchors.margins:12;spacing:8
                Text {Layout.fillWidth:true;text:root.pendingNetwork?"Password for "+root.pendingNetwork.ssid:"";textFormat:Text.PlainText;wrapMode:Text.Wrap;color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeBody}
                AuroraTextField {id:passwordInput;objectName:"networkPassword";Layout.fillWidth:true;echoMode:TextInput.Password;placeholderText:"Wi-Fi password";Accessible.name:"Wi-Fi password";onAccepted:if(root.pendingNetwork&&text.length>0&&!root.busy&&!scan.running){root.connectDevice(root.pendingNetwork,text);clear();}}
                RowLayout {Layout.fillWidth:true
                    PanelButton {objectName:"networkPasswordCancel";label:"Cancel";onClicked:{root.pendingNetwork=null;passwordInput.clear();}}
                    Item {Layout.fillWidth:true}
                    PanelButton {objectName:"networkPasswordConnect";label:"Connect";accented:true;enabled:root.pendingNetwork!==null&&passwordInput.text.length>0&&!root.busy&&!scan.running;onClicked:{root.connectDevice(root.pendingNetwork,passwordInput.text);passwordInput.clear();}}
                }
            }
        }
        ScrollView {
            id:deviceScroll;Layout.fillWidth:true;Layout.fillHeight:true;clip:true;contentWidth:availableWidth
            ScrollBar.horizontal.policy:ScrollBar.AlwaysOff
            ScrollBar.vertical:MenuScrollBar {}
            ColumnLayout {
                width:deviceScroll.availableWidth;spacing:8
                Text {visible:root.connected.length>0&&root.available.length>0;Layout.fillWidth:true;text:root.state.connectionState==="connecting"?"Connection":"Connected";color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail;font.weight:Font.Medium}
                Repeater {model:root.connected;DeviceRow {required property var modelData;device:modelData;isConnected:true;Layout.fillWidth:true}}
                Text {visible:root.available.length>0;Layout.fillWidth:true;Layout.topMargin:root.connected.length?6:0;text:root.activeMode==="bt"?"Devices":root.activeMode==="wifi"?"Networks":"Wired connection";color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail;font.weight:Font.Medium}
                Repeater {model:root.available;DeviceRow {required property var modelData;device:modelData;Layout.fillWidth:true}}
                MenuEmptyState {
                    visible: root.connected.length === 0 && root.available.length === 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.max(implicitHeight, deviceScroll.availableHeight)
                    iconName: root.headerIcon
                    title: !root.loaded ? (root.failed ? "Device information unavailable" : "Looking for devices…")
                        : !root.state.present ? "No " + root.title + " adapter detected"
                        : root.activeMode === "eth" ? "Ethernet disconnected"
                        : root.state.power !== "on" ? root.title + " is off"
                        : scan.running ? "Searching nearby…" : root.activeMode === "bt" ? "No devices found" : "No networks found"
                    detail: !root.loaded || !root.state.present ? ""
                        : root.activeMode === "eth" ? "Connect an Ethernet cable to get online."
                        : root.state.power !== "on" ? "Turn on " + root.title + " to see available devices."
                        : scan.running ? "" : "Select Scan to look again."
                }
            }
        }
    }
    component DeviceRow:Rectangle {
        id:row
        property var device
        property bool isConnected:false
        readonly property bool working:root.busy&&root.operationMode===root.activeMode&&root.busyId===device.id
        readonly property string deviceName:device.ssid||device.name||"Device"
        readonly property string actionLabel:isConnected?"Disconnect":root.activeMode==="bt"&&device.action==="Pair"?"Pair":"Connect"
        readonly property string connectionState:device.connectionState||(isConnected?"connected":"disconnected")
        readonly property int batteryPercent: Number(device.battery) > 0 && Number(device.battery) <= 100 ? Math.round(Number(device.battery)) : -1
        readonly property string rowError:root.errorId===device.id?root.errorMessage:""
        readonly property string detail:working?root.busyLabel:connectionState==="connecting"?"Connecting…":isConnected?"Connected"+(device.ip&&device.ip!=="No IP"?" · "+device.ip:""):root.activeMode==="bt"?(device.action==="Pair"?"Not paired":"Paired · Disconnected"):root.activeMode==="eth"?(device.carrier===false?"Cable unplugged":"Disconnected"):"Not connected"+(device.signal!==undefined?" · "+device.signal+"% signal":"")
        objectName:"networkDevice-"+device.id
        implicitHeight:Math.max(76,rowContents.implicitHeight+24)
        radius:14;color:isConnected?root.theme.selection:root.theme.surface0;border.width:1;border.color:working?root.theme.hoverOutline:isConnected?root.theme.focusRing:"transparent"
        Rectangle {visible:false;anchors.left:parent.left;anchors.leftMargin:2;anchors.verticalCenter:parent.verticalCenter;width:3;height:20;radius:1.5;color:root.theme.blue}
        ColumnLayout {id:rowContents;anchors.left:parent.left;anchors.right:parent.right;anchors.top:parent.top;anchors.margins:12;spacing:6
            RowLayout {Layout.fillWidth:true;spacing:10
                Rectangle {Layout.preferredWidth:36;Layout.preferredHeight:36;Layout.alignment:Qt.AlignTop;radius:18;color:root.activeMode==="bt"?(row.isConnected?root.theme.blue:root.theme.surface2):root.theme.iconWell
                    AuroraIcon {anchors.centerIn:parent;width:22;height:22;iconName:root.headerIcon;colored:UiPreferences.colorfulControls;visible:root.activeMode!=="bt"&&(!row.working||UiPreferences.reducedMotion)}
                    Text {anchors.centerIn:parent;visible:root.activeMode==="bt"&&(!row.working||UiPreferences.reducedMotion);text:row.device.icon||"󰂯";font.family:"Iosevka Nerd Font";font.pixelSize:20;color:"white"}
                    BusyIndicator {anchors.centerIn:parent;width:24;height:24;running:row.working&&!UiPreferences.reducedMotion;visible:running}
                }
                ColumnLayout {Layout.fillWidth:true;Layout.minimumWidth:0;spacing:4
                    Text {objectName:"deviceName-"+row.device.id;Layout.fillWidth:true;Layout.minimumWidth:0;text:row.deviceName;textFormat:Text.PlainText;wrapMode:Text.Wrap;lineHeight:UiPreferences.lineHeight;color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody;font.weight:Font.DemiBold}
                    Text {objectName:"deviceStatus-"+row.device.id;Layout.fillWidth:true;Layout.minimumWidth:0;text:row.detail;textFormat:Text.PlainText;wrapMode:Text.Wrap;color:row.working||row.isConnected?root.theme.sapphire:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail}
                }
                ColumnLayout {
                    visible:root.activeMode==="bt"&&row.batteryPercent>=0;spacing:3
                    Rectangle {Layout.alignment:Qt.AlignHCenter;width:24;height:12;radius:3;color:"transparent";border.width:1;border.color:root.theme.subtext0
                        Rectangle {x:2;y:2;width:18*Math.max(0,row.batteryPercent)/100;height:8;radius:1;color:row.batteryPercent<=20?root.theme.red:root.theme.green}
                        Rectangle {x:25;y:4;width:2;height:4;radius:1;color:root.theme.subtext0}}
                    Text {text:row.batteryPercent+"%";font.family:UiPreferences.fontFamily;font.pixelSize:11;color:root.theme.subtext0;Accessible.name:"Battery "+row.batteryPercent+" percent"}
                }
                PanelButton {
                    objectName:"deviceAction-"+row.device.id;Layout.minimumWidth:104;Layout.alignment:Qt.AlignVCenter
                    label:row.actionLabel;enabled:root.loaded&&!root.failed&&!root.busy&&!scan.running
                    Accessible.name:label+" "+row.deviceName;Accessible.description:row.detail
                    onClicked:{
                        if(row.isConnected)root.run(root.activeMode==="bt"?["python3",root.scripts+"bluetooth_state.py","--disconnect",row.device.mac]:["nmcli","device","disconnect",row.device.device||row.device.id],"Disconnecting…",row.device.id);
                        else if(root.activeMode==="wifi"&&row.device.security&&row.device.security!=="--"){root.pendingNetwork=row.device;passwordInput.clear();passwordInput.forceActiveFocus();}
                        else root.connectDevice(row.device,"");
                    }
                }
            }
            Text {objectName:"deviceError-"+row.device.id;Layout.fillWidth:true;visible:row.rowError!=="";text:row.rowError;textFormat:Text.PlainText;wrapMode:Text.Wrap;color:root.theme.red;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail}
        }
    }
}
