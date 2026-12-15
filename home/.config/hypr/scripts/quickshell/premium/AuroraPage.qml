import QtQuick
import "../"
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
Panel {
    activityPending: root.busy
    id: root
    headerIcon:activeMode==="profiles"?"profiles":"versions"
    accentColor:theme.blue

    property string activeMode: "versions"
    property var releases: []
    property var profiles: ({})
    property string lastApplied: "Custom"
    property string chosenProfile: "Work"
    property string pendingRestore: ""
    property string message: ""
    property bool failed: false
    property bool refreshQueued: false
    title: activeMode === "profiles" ? "Personal profiles" : "Versions & recovery"
    readonly property bool busy: worker.running
    readonly property bool dirty: activeMode === "profiles" && !!profiles[chosenProfile] &&
        (quiet.checked !== profiles[chosenProfile].quiet || popups.checked !== profiles[chosenProfile].pausePopups || awake.checked !== profiles[chosenProfile].keepAwake)
    function reset() { if (!busy) loadProfile(); }
    function run(action,args) {
        if(worker.running) return;
        failed=false;message="Working…";
        worker.command=["python3",Quickshell.env("HOME")+"/.config/hypr/scripts/aurora.py",action].concat(args || []);worker.running=true;
    }
    function refresh() {if(worker.running){refreshQueued=true;return;}pendingRestore="";run(activeMode === "profiles" ? "profiles" : "releases",[]);}
    function loadProfile() {
        let p=profiles[chosenProfile];if(!p)return;
        quiet.checked=p.quiet;popups.checked=p.pausePopups;awake.checked=p.keepAwake;
    }
    Component.onCompleted: refresh()
    onActiveModeChanged: refresh()
    onChosenProfileChanged: loadProfile()
    Process {
        id: worker
        onExited: {if(root.refreshQueued){root.refreshQueued=false;Qt.callLater(() => {if(root && typeof root.refresh === "function" && typeof root.run === "function") root.refresh();});}}
        stdout: StdioCollector {onStreamFinished:{
            try {let d=JSON.parse(text);root.failed=!!d.error;root.message=d.error || d.message || "";if(d.releases)root.releases=d.releases;if(d.profiles){root.profiles=d.profiles;root.lastApplied=d.active;root.loadProfile();}if(d.snapshot)root.refreshQueued=true;}
            catch(_){root.failed=true;root.message="Could not read Nova settings.";}
        }}
    }
    ScrollView {
        id: scroll
        anchors.fill:parent;contentWidth:availableWidth;clip:true
        ColumnLayout {
            width:scroll.availableWidth;spacing:16
            Text {font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;Layout.fillWidth:true;visible:root.message!=="";text:root.message;color:root.failed?root.theme.red:root.theme.subtext0;font.pixelSize:root.theme.typeBody;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight}
            ColumnLayout {
                visible:root.activeMode==="versions";Layout.fillWidth:true;spacing:14
                Text {font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;Layout.fillWidth:true;text:"Save your setup before experimenting. Restoring replaces desktop configuration and saves your current setup first. Applications stay open.";color:root.theme.subtext0;font.pixelSize:root.theme.typeBody;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight}
                PanelButton {Layout.fillWidth:true;label:"Save current setup as a snapshot";enabled:!worker.running;onClicked:root.run("snapshot",[])}
                PanelButton {label:"Refresh saved versions";enabled:!worker.running;onClicked:root.refresh()}
                Text {font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;visible:!worker.running && root.releases.length===0;text:"No snapshots have been saved yet.";color:root.theme.subtext0;font.pixelSize:root.theme.typeBody}
                Repeater {
                    model:root.releases
                    Rectangle {
                        required property var modelData
                        Layout.fillWidth:true;implicitHeight:releaseContent.implicitHeight+28;radius: root.theme.radiusCard;color:root.theme.surface0
                        ColumnLayout {
                            id:releaseContent;anchors.left:parent.left;anchors.right:parent.right;anchors.top:parent.top;anchors.margins:14;spacing:10
                            Text {font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;Layout.fillWidth:true;text:modelData.name + (modelData.version ? " · " + modelData.version : "");color:root.theme.text;font.pixelSize:UiPreferences.fontSize(16);font.bold:true;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight}
                            Text {font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;text:Qt.formatDateTime(new Date(modelData.date),"d MMM yyyy · HH:mm");color:root.theme.subtext0;font.pixelSize:root.theme.typeBody}
                            Text {font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;Layout.fillWidth:true;text:modelData.notes;textFormat:Text.PlainText;color:root.theme.subtext0;font.pixelSize:root.theme.typeBody;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight}
                            PanelButton {label:"Restore this setup…";enabled:!worker.running;onClicked:root.pendingRestore=modelData.id}
                            RowLayout {
                                visible:root.pendingRestore===modelData.id
                                PanelButton {label:"Confirm restore";enabled:!worker.running;onClicked:{let id=root.pendingRestore;root.pendingRestore="";root.run("restore",[id]);}}
                                PanelButton {label:"Cancel";onClicked:root.pendingRestore=""}
                            }
                        }
                    }
                }
            }
            ColumnLayout {
                visible:root.activeMode==="profiles";Layout.fillWidth:true;spacing:14
                Text {font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;Layout.fillWidth:true;text:"Last applied: " + root.lastApplied + ". Choose a profile, review its effects, then apply it. Profiles leave your sound, applications, and automatic lock/sleep timings alone.";color:root.theme.subtext0;font.pixelSize:root.theme.typeBody;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight}
                RowLayout {
                    Repeater {model:["Work","Gaming","Quiet"];PanelButton {required property string modelData;label:modelData;accented:root.chosenProfile===modelData;enabled:!root.busy&&(!root.dirty||root.chosenProfile===modelData);onClicked:root.chosenProfile=modelData}}
                }
                PanelCheckBox {id:quiet;text:"Simplify the bar with Do Not Disturb"}
                PanelCheckBox {id:popups;text:"Pause notification popups"}
                PanelCheckBox {id:awake;text:"Keep Awake while this profile is applied"}
                PanelNotice {Layout.fillWidth:true;visible:root.dirty;text:"Unapplied profile edits. Save them or reset the preview before switching or applying a profile."}
                PanelButton {label:"Reset profile preview";quiet:true;visible:root.dirty;enabled:!root.busy;onClicked:root.reset()}
                PanelButton {Layout.fillWidth:true;label:"Save " + root.chosenProfile + " profile";enabled:!worker.running;onClicked:root.run("profile-save",[root.chosenProfile,JSON.stringify({quiet:quiet.checked,pausePopups:popups.checked,keepAwake:awake.checked})])}
                PanelButton {Layout.fillWidth:true;label:"Apply saved " + root.chosenProfile + " profile";enabled:!worker.running&&!root.dirty;onClicked:root.run("profile-apply",[root.chosenProfile])}
                PanelButton {Layout.fillWidth:true;label:"Restore choices from before profiles";enabled:!worker.running && root.lastApplied!=="Custom";onClicked:root.run("profile-reset",[])}
                Text {font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;Layout.fillWidth:true;text:"Keep Awake prevents automatic locking or sleep while enabled. You can switch it off in Controls or restore your previous choices here.";color:root.theme.subtext0;font.pixelSize:root.theme.typeBody;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight}
            }
        }
    }
}
