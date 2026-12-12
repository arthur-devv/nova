import QtQuick
import Quickshell
import Quickshell.Io
Scope {
    id:root
    property var model
    property bool ready:false
    signal expire(int uid)
    function trim() {
        if(!model)return;
        const cutoff=Date.now()-AuroraControl.preferences.retentionDays*86400000;
        let ids=[];for(let i=model.count-1;i>=0;i--)if(model.get(i).receivedAt<cutoff || i>=200)ids.push(model.get(i).uid);
        ids.forEach(uid=>root.expire(uid));
    }
    function save() {
        if(!ready || saver.running)return;
        let rows=[];if(model)for(let i=0;i<model.count;i++){let n=model.get(i);rows.push({appName:n.appName,summary:n.summary,body:n.body,iconPath:n.iconPath || "",isRead:!!n.isRead,receivedAt:n.receivedAt});}
        saver.command=["python3",AuroraControl.backend,"history-save",JSON.stringify(rows)];saver.running=true;
    }
    Process {
        id:loader;running:true;command:["python3",AuroraControl.backend,"history-load"]
        stdout:StdioCollector {onStreamFinished:{try{let d=JSON.parse(text);let rows=d.history || [];rows.forEach((n,i)=>root.model.append(Object.assign({},n,{uid:-i-1,actionsJson:"[]",notif:null})));}catch(e){console.warn("Notification history could not be loaded",e);}}}
        onExited:{root.ready=true;root.trim();saveDelay.restart();}
    }
    Process {id:saver;onExited:{if(root.dirty){root.dirty=false;saveDelay.restart();}}}
    property bool dirty:false
    Timer {id:saveDelay;interval:300;onTriggered:{if(saver.running)root.dirty=true;else root.save();}}
    Connections {target:root.model;ignoreUnknownSignals:true;function onDataChanged(){if(root.ready)saveDelay.restart();}function onCountChanged(){if(root.ready)saveDelay.restart();}}
    Connections {target:AuroraControl;function onPreferencesChanged(){if(root.ready){root.trim();saveDelay.restart();}}}
    Timer {interval:60000;running:true;repeat:true;onTriggered:root.trim()}
}
