pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
QtObject {
    id:root
    property var outputs:[]
    property var inputs:[]
    property var apps:[]
    property var preferences:({preferredOutput:"",fallbackOutput:"",automatic:false})
    property bool loaded:false
    property string error:""
    property bool refreshPending:false
    property var jobs:[]
    readonly property bool available:loaded && error===""
    readonly property var output:outputs.find(o=>o.is_default) || null
    readonly property var input:inputs.find(o=>o.is_default) || null
    readonly property string scripts:Quickshell.env("HOME")+"/.config/hypr/scripts/quickshell/volume/"
    function refresh() {refreshPending=true;pump();}
    function setPreference(action,value) {let next=jobs.slice();next.push([action,value]);jobs=next;pump();}
    function pump() {
        if(worker.running)return;
        let args=["state"];
        if(jobs.length){let next=jobs.slice();args=next.shift();jobs=next;}else if(!refreshPending)return;
        refreshPending=false;worker.action=args[0];worker.command=["python3",scripts+"audio_policy.py"].concat(args);worker.running=true;
    }
    Component.onCompleted:refresh()
    property var worker:Process {
        property string action:"state"
        stdout:StdioCollector {onStreamFinished:{try {
            let d=JSON.parse(text);root.loaded=true;root.error=d.error || "";
            if(d.preferences)root.preferences=d.preferences;
            if(!d.error){root.outputs=d.outputs || [];root.inputs=d.inputs || [];root.apps=d.apps || [];if(d.routingMessage)AuroraFeedback.show(d.routingMessage);}
            else if(root.worker.action!=="state")AuroraFeedback.show(d.error);
        }catch(e){root.loaded=true;root.error="Sound service unavailable. Reconnecting…";}}}
        onExited:(code,status)=>{if(code!==0 && !root.error)root.error="Sound service unavailable. Reconnecting…";if(root.error)recovery.restart();Qt.callLater(()=>{if(root && typeof root.pump==="function")root.pump()});}
    }
    property var watch:Process {
        command:["pactl","subscribe"];running:true
        stdout:SplitParser {onRead:data=>{if(/sink|source|server|card/.test(data))change.restart();}}
        onExited:retry.restart()
    }
    property var change:Timer {interval:120;onTriggered:root.refresh()}
    property var retry:Timer {interval:2000;onTriggered:{if(!watch.running)watch.running=true;root.refresh();}}
    property var recovery:Timer {interval:5000;onTriggered:root.refresh()}
    property var prefReader:FileView {path:Quickshell.env("HOME")+"/.config/hypr/aurora-audio.json";watchChanges:true;onFileChanged:{reload();root.refresh();}}
}
