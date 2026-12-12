pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
QtObject {
    id: root
    property var preferences: ({persistHistory:false,retentionDays:7,silenceUntil:0,appPopups:{},workspaceNames:{},recentActions:[]})
    property bool dndEnabled:false
    property bool quietEnabled:false
    property bool focusEnabled:false
    property bool desktopLocked:false
    readonly property bool notificationsMuted:dndEnabled||quietEnabled||focusEnabled||desktopLocked
    property double now:Date.now()
    property var queue:[]
    property string message:""
    property string error:""
    readonly property string backend:Quickshell.env("HOME")+"/.config/hypr/scripts/aurora-control.py"
    function appEnabled(name) { return preferences.appPopups[name] !== false; }
    function workspaceName(id) {return preferences.workspaceNames[String(id)] || "";}
    function silence(value) { run("silence",[value]); }
    function run(action,args) {
        let q=queue.slice();q.push([action,args || []]);queue=q;pump();
    }
    function pump() {
        if(worker.running || queue.length===0)return;
        let q=queue.slice(), job=q.shift();queue=q;error="";
        worker.action=job[0];worker.command=["python3",backend,job[0]].concat(job[1]);worker.running=true;
    }
    property var reader:FileView {
        path:Quickshell.env("HOME")+"/.config/hypr/aurora-control.json"
        watchChanges:true
        onFileChanged:reload()
        onLoaded:{try {root.preferences=Object.assign({},root.preferences,JSON.parse(text()));}catch(e){root.error="Could not read Nova preferences."}}
    }
    property var dndReader:FileView {
        path:Quickshell.env("HOME")+"/.cache/quickshell/dnd/state"
        watchChanges:true;onFileChanged:reload()
        onLoaded:root.dndEnabled=text().trim()==="1"
    }
    property var quietReader:FileView {
        path:Quickshell.env("HOME")+"/.cache/quickshell/quiet-mode/state"
        watchChanges:true;onFileChanged:reload()
        onLoaded:root.quietEnabled=text().trim()==="1"
    }
    property var focusReader:FileView {
        path:Quickshell.env("HOME")+"/.cache/quickshell/focus-mode/state"
        watchChanges:true;onFileChanged:reload();printErrors:false
        onLoaded:root.focusEnabled=text().trim()==="1"
        onLoadFailed:root.focusEnabled=false
    }
    property var lockReader:FileView {
        path:Quickshell.env("XDG_RUNTIME_DIR")+"/quickshell/notification-privacy/state"
        watchChanges:true;onFileChanged:reload();printErrors:false
        onLoaded:root.desktopLocked=text().trim()==="1"
        onLoadFailed:root.desktopLocked=false
    }
    property var worker:Process {
        property string action:""
        stdout:StdioCollector {onStreamFinished:{try {let d=JSON.parse(text);root.error=d.error || "";root.message=d.error?"":d.message || "Saved";if(d.preferences)root.preferences=d.preferences;if(d.error)AuroraFeedback.show(d.error);else if(root.worker.action==="bell-toggle"){if(d.silenced)DesktopNavigation.navigate("clear-notifications");}else if(!["recent","history-save","expire-silence","silence","notification-settings","app-popups"].includes(root.worker.action))AuroraFeedback.show(root.worker.action==="appearance"?"Appearance saved":root.worker.action==="silence"?"Notification preference saved":d.message || "Saved");}catch(e){root.error="Could not save the change."}}}
        onExited:(code,status)=>{if(code!==0 && !root.error)root.error="The action failed. Try again.";root.reader.reload();root.dndReader.reload();Qt.callLater(()=>{if(root && typeof root.pump==="function")root.pump()});}
    }
    property var expiry:Timer {
        interval:1000;running:true;repeat:true
        onTriggered:{root.focusReader.reload();root.lockReader.reload();root.now=Date.now();if(root.preferences.silenceUntil>0 && root.preferences.silenceUntil<=root.now && !root.worker.running)root.run("expire-silence",[]);}
    }
}
