pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
QtObject {
 id:root
 property var apps:[]
 property bool loaded:false
 property bool failed:false
 function refresh(){if(!worker.running)worker.running=true;}
 Component.onCompleted:refresh()
 property var worker:Process {command:["python3",Quickshell.env("HOME")+"/.config/hypr/scripts/quickshell/applauncher/app_fetcher.py"];stdout:StdioCollector{onStreamFinished:{try{root.apps=JSON.parse(text);root.loaded=true;root.failed=false;}catch(e){root.failed=true;}}}}
 property var watch:Process {command:["bash","-c","dirs=(); for dir in \"$HOME/.local/share/applications\" /usr/share/applications /usr/local/share/applications /var/lib/flatpak/exports/share/applications \"$HOME/.local/share/flatpak/exports/share/applications\"; do [[ -d \"$dir\" ]] && dirs+=(\"$dir\"); done; exec inotifywait -m -r -e create,delete,moved_to,moved_from,close_write \"${dirs[@]}\""];running:true;stdout:SplitParser{onRead:data=>debounce.restart()}
 onExited:retry.restart()}
 property var debounce:Timer{interval:400;onTriggered:root.refresh()}
 property var retry:Timer{interval:60000;onTriggered:{root.refresh();if(!watch.running)watch.running=true;}}
}
