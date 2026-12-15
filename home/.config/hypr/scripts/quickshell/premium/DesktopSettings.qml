import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"
Panel {
    id: root
    activityPending: worker.running
    headerIcon:activeMode==="power"?"power":activeMode==="calendar"?"calendar":activeMode==="displays"?"displays":activeMode==="recovery"?"recovery":"appearance"
    accentColor:theme.blue

    property string activeMode: "power"
    property var settingsState: ({idle:{lock:60,sleep:0},preferences:{}})
    property var calendars: []
    property var monitors: []
    property var chosenCalendars: []
    property string account: ""
    property string lastSuccess: ""
    property bool refreshPending: false
    property string message: ""
    property bool failed: false
    property int lockMinutes: 60
    property int sleepMinutes: 0
    property alias confirmAction: settingsPower.pendingAction
    property string brightnessSerial: ""
    property int brightness: 0
    property int brightnessMaximum: 100
    readonly property var lockOptions: [0,5,15,30,60,120]
    readonly property var sleepOptions: [0,15,30,60,120]
    readonly property string backend: Quickshell.env("HOME") + "/.config/hypr/scripts/desktop-settings.py"
    title: activeMode === "power" ? "Power & locking" : activeMode === "calendar" ? "Calendar settings" : activeMode === "displays" ? "Displays" : activeMode === "appearance" ? "Appearance & accessibility" : "Desktop recovery"
    function run(action,args) {
        if (worker.running) return;
        failed=false; message="Working…";
        worker.action=action;
        worker.command=["python3",backend,action].concat(args || []);
        worker.running=true;
    }
    function refresh() {
        confirmAction="";
        if (worker.running) { refreshPending=true; return; }
        run(activeMode === "calendar" ? "calendar" : activeMode === "displays" ? "displays" : "state",[]);
    }
    onActiveModeChanged: if (visible) refresh()
    onVisibleChanged: if (visible) refresh()
    Component.onCompleted: refresh()
    Process {
        id: worker
        property string action: ""
        property bool received: false
        onStarted: received=false
        stdout: StdioCollector { onStreamFinished: {
            try {
                let d=JSON.parse(text);worker.received=true;
                root.failed=!!d.error;root.message=d.error || d.message || "";
                if(d.idle) {root.settingsState=d;root.lockMinutes=d.idle.lock;root.sleepMinutes=d.idle.sleep;}
                if(d.account!==undefined) root.account=d.account;
                if(d.calendars) {root.calendars=d.calendars;root.chosenCalendars=d.calendars.filter(c=>c.selected).map(c=>c.id);}
                if(d.lastSuccess!==undefined) root.lastSuccess=d.lastSuccess || "";
                if(d.monitors) root.monitors=d.monitors;
                if(d.brightness!==undefined) {root.brightness=d.brightness;root.brightnessMaximum=d.maximum;root.brightnessSerial=d.serial;}
            } catch (_) {root.failed=true;root.message="Could not read settings. Try again.";}
        } }
        onExited: (code,status) => {if(root.refreshPending) {root.refreshPending=false;Qt.callLater(() => {if(root && typeof root.refresh === "function" && typeof root.run === "function") root.refresh();});} if(code!==0 && !received) {root.failed=true;root.message="The action failed. Try again.";} }
    }
    ScrollView {
        id: settingsScroll
        anchors.fill: parent
        contentWidth: Math.max(0, availableWidth - 12)
        clip: true
        ScrollBar.vertical: MenuScrollBar {parent:settingsScroll;anchors.top:parent.top;anchors.bottom:parent.bottom;anchors.right:parent.right}
        ColumnLayout {
            width: settingsScroll.contentWidth; spacing: 14
            Text { Layout.fillWidth:true;visible:root.message!=="";text:root.message;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.failed?root.theme.red:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody }
            ColumnLayout {
                visible:root.activeMode==="power";Layout.fillWidth:true;spacing:12
                PowerActions {id:settingsPower;objectName:"settingsPowerActions";Layout.fillWidth:true;busy:worker.running;onActionRequested:action=>root.run("power",[action])}
                Rectangle {Layout.fillWidth:true;Layout.preferredHeight:1;color:root.theme.outline;Layout.topMargin:8;Layout.bottomMargin:8}
                Text { text:"Automatic behaviour";color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(16);font.bold:true }
                Text { Layout.fillWidth:true;text:"These settings apply when you are not using the keyboard or mouse. Choose Never to keep the PC awake during viewing or gaming.";wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody }
                Text {font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing; text:"Automatically lock";color:root.theme.text;font.pixelSize:root.theme.typeBody }
                AuroraComboBox { Layout.fillWidth:true;model:["Never","After 5 minutes","After 15 minutes","After 30 minutes","After 1 hour","After 2 hours"];currentIndex:root.lockOptions.indexOf(root.lockMinutes);onActivated:root.lockMinutes=root.lockOptions[currentIndex];Accessible.name:"Automatic lock time" }
                Text {font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing; text:"Automatically sleep";color:root.theme.text;font.pixelSize:root.theme.typeBody }
                AuroraComboBox { Layout.fillWidth:true;model:["Never","After 15 minutes","After 30 minutes","After 1 hour","After 2 hours"];currentIndex:root.sleepOptions.indexOf(root.sleepMinutes);onActivated:root.sleepMinutes=root.sleepOptions[currentIndex];Accessible.name:"Automatic sleep time" }
                Text {font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing; Layout.fillWidth:true;text:root.settingsState.idle.screen ? "Screens turn off after " + root.settingsState.idle.screen + " minutes." : "Automatic screen-off is disabled.";color:root.theme.subtext0;font.pixelSize:root.theme.typeBody;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight }
                PanelButton { Layout.fillWidth:true;label:"Save automatic behaviour";enabled:!worker.running;onClicked:root.run("idle",[String(root.lockMinutes),String(root.sleepMinutes)]) }

            }
            ColumnLayout {
                visible:root.activeMode==="calendar";Layout.fillWidth:true;spacing:12
                Text {font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing; Layout.fillWidth:true;text:root.account || "Google Calendar connection";textFormat:Text.PlainText;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.text;font.pixelSize:UiPreferences.fontSize(15);font.bold:true }
                Text {font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing; Layout.fillWidth:true;text:root.lastSuccess ? "Last successful sync: " + Qt.formatDateTime(new Date(root.lastSuccess),"d MMM, HH:mm") : "No successful sync time recorded";wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.subtext0;font.pixelSize:root.theme.typeBody }
                RowLayout {
                    PanelButton { label:"Refresh events";enabled:!worker.running;onClicked:root.run("calendar-sync",[]) }
                    PanelButton { label:"Reconnect Google";onClicked:{Quickshell.execDetached(["python3",Quickshell.env("HOME")+"/.config/hypr/scripts/quickshell/calendar/gcal.py","--reconnect"]);root.close();} }
                }
                Text {font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing; text:"Calendars to show";color:root.theme.text;font.pixelSize:UiPreferences.fontSize(15);font.bold:true }
                Repeater {
                    model:root.calendars
                    PanelCheckBox { required property var modelData;Layout.fillWidth:true;text:modelData.name;checked:root.chosenCalendars.indexOf(modelData.id)!==-1;onToggled:{let ids=root.chosenCalendars.slice();if(checked && ids.indexOf(modelData.id)===-1) ids.push(modelData.id);if(!checked) ids=ids.filter(id=>id!==modelData.id);root.chosenCalendars=ids;} }
                }
                PanelButton { Layout.fillWidth:true;label:"Save selected calendars";enabled:root.calendars.length>0 && !worker.running;onClicked:root.run("calendar-save",[JSON.stringify(root.chosenCalendars)]) }
                PanelButton { Layout.fillWidth:true;label:"Open calendar";onClicked:root.open("monthcalendar") }
            }
            ColumnLayout {
                visible:root.activeMode==="displays";Layout.fillWidth:true;spacing:12
                PanelButton { Layout.fillWidth:true;label:"Arrangement, resolution & refresh rate";onClicked:root.open("settings","displays") }
                PanelButton { Layout.fillWidth:true;label:"Identify monitors";onClicked:identify.running=true;enabled:!identify.running }
                LinkedBrightness {Layout.fillWidth:true}
                Repeater {
                    model:root.monitors
                    Rectangle {
                        required property var modelData
                        Layout.fillWidth:true;implicitHeight:displayColumn.implicitHeight+24;radius: root.theme.radiusCard;color:root.theme.surface0
                        ColumnLayout {
                            id:displayColumn;x:12;y:12;width:parent.width-24;spacing:8
                            Text {font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing; Layout.fillWidth:true;text:modelData.model + " · " + modelData.name;textFormat:Text.PlainText;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.text;font.pixelSize:UiPreferences.fontSize(15);font.bold:true }
                            Text {font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing; Layout.fillWidth:true;text:modelData.width+" × "+modelData.height+" · "+modelData.rate+" Hz · scale "+modelData.scale+"\nPosition: "+modelData.x+", "+modelData.y;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.subtext0;font.pixelSize:root.theme.typeBody }

                        }
                    }
                }
            }
            ColumnLayout {
                visible:root.activeMode==="appearance";Layout.fillWidth:true;spacing:12
                PanelCheckBox { text:"Reduce menu motion";checked:UiPreferences.reducedMotion;enabled:!worker.running;onToggled:root.run("preferences",[JSON.stringify({reducedMotion:checked,highContrast:UiPreferences.highContrast})]) }
                PanelCheckBox { text:"Higher menu contrast";checked:UiPreferences.highContrast;enabled:!worker.running;onToggled:root.run("preferences",[JSON.stringify({reducedMotion:UiPreferences.reducedMotion,highContrast:checked})]) }
                PanelButton { Layout.fillWidth:true;label:"UI scale & keyboard layouts";onClicked:root.open("settings","general") }
                PanelButton { Layout.fillWidth:true;label:"Choose wallpaper";onClicked:root.open("wallpaper") }
                PanelButton { Layout.fillWidth:true;label:"Keyboard shortcuts";onClicked:root.open("settings","keyboard") }
                PanelButton { Layout.fillWidth:true;label:"Startup applications";onClicked:root.open("settings","startup") }
            }
            ColumnLayout {
                visible:root.activeMode==="recovery";Layout.fillWidth:true;spacing:12
                Text {font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing; Layout.fillWidth:true;text:"Rebuild the bar if it disappears. Your applications remain open.";wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.subtext0;font.pixelSize:root.theme.typeBody }
                PanelButton { Layout.fillWidth:true;label:repair.running?"Restoring…":"Restore bar";enabled:!repair.running;onClicked:repair.running=true }
                PanelButton { Layout.fillWidth:true;label:"Check desktop status";enabled:!diagnostic.running;onClicked:diagnostic.running=true }
            }
        }
    }
    Process { id:repair;command:["bash",Quickshell.env("HOME")+"/.config/hypr/scripts/restore-bar.sh"];onExited:(code,status)=>{root.failed=code!==0;root.message=code===0?"Bar restored":"The bar could not be restored.";} }
    Process { id:diagnostic;command:["hyprctl","configerrors"];stdout:StdioCollector {onStreamFinished:{root.failed=text.trim()!=="";root.message=text.trim() || "No desktop configuration errors.";}} }
    Process { id:identify;command:["quickshell","-p",Quickshell.env("HOME")+"/.config/hypr/scripts/quickshell/premium/IdentifyDisplays.qml"];onExited:(code,status)=>{root.failed=code!==0;root.message=code===0?"Monitor labels shown":"Could not identify monitors.";} }
}
