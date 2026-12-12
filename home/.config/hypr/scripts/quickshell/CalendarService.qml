pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
QtObject {
 id:root
 property var events:[]
 property bool loaded:false
 property bool stale:false
 property bool needsSignIn:false
 property string lastSuccess:""
 property string status:"Loading calendars…"
 readonly property bool busy:worker.running
 property double lastAttempt:0
 function accept(text){try{let d=JSON.parse(text);events=d.events||[];loaded=true;stale=!!d.stale||(d.errors||[]).length>0;needsSignIn=(d.errors||[]).some(e=>/sign-in|reconnect|expired/i.test(e));lastSuccess=d.last_success||"";status=needsSignIn?"Reconnect Google to refresh saved events":(d.errors||[]).includes("not configured")?"Link a calendar in Settings":stale?"Showing saved events · refresh unavailable":"Calendars up to date";}catch(e){status="Could not refresh calendars · showing saved events";stale=true;}}
 function refresh(force){if(worker.running||(!force&&Date.now()-lastAttempt<60000))return;lastAttempt=Date.now();worker.command=["python3",Quickshell.env("HOME")+"/.config/hypr/scripts/quickshell/calendar/gcal.py","--json"].concat(force?["--force"]:[]);worker.running=true;}
 Component.onCompleted:refresh(false)
 property var cache:FileView {path:Quickshell.env("HOME")+"/.cache/quickshell/calendar/events.json";watchChanges:true;onLoaded:root.accept(text());onFileChanged:reload()}
 property var worker:Process {stdout:StdioCollector{onStreamFinished:root.accept(text)}
 onExited:(code,status)=>{if(code!==0){root.stale=true;root.status="Could not refresh calendars · showing saved events";}}}
 property var timer:Timer {interval:300000;running:true;repeat:true;onTriggered:root.refresh(false)}
}
