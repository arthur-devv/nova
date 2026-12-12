pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
QtObject {
 id:root
 property var state:({character:{name:"Player",level:1,xp:0,current:0,required:100,fraction:0,title:"The Builder",avatar:""},attributes:[],skills:[],activities:[],events:[],quests:[],achievements:[],daily:[],monthly:[],timeline:[],weekly:[],audit:[],pending:0,budget:{daily:0,weekly:0},preferences:{enabled:true,detection:false,apps:{},integrations:{}}})
 property var service:({state:"Connecting…"})
 property string message:""
 property bool failed:false
 property bool loaded:false
 readonly property bool busy:worker.running
 readonly property string dataDir:Quickshell.env("NOVA_CHARACTER_DATA") || (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME")+"/.local/share")+"/nova-character"
 readonly property string backend:Quickshell.env("NOVA_CHARACTER_BACKEND") || Quickshell.env("HOME")+"/.local/lib/nova-character/nova_character.py"
 signal succeeded(string action)
 function run(action,payload) {if(worker.running)return;message="";failed=false;worker.action=action;worker.received=false;worker.command=["python3",backend,action,JSON.stringify(payload || {})];worker.running=true;}
 function launch(page) {DesktopNavigation.navigate("navigate", "character", page || "Overview");}
 function skillName(id) {let s=state.skills.find(s=>s.id===id);return s?s.name:id;}
 function stamp(value) {return value?new Date(value).toLocaleString(Qt.locale(),"d MMM, hh:mm"):"";}
 Component.onCompleted:run("state",{})
 property var reader:FileView {path:root.dataDir+"/state.json";watchChanges:true;onFileChanged:reload();onLoaded:{try{root.state=JSON.parse(text());root.loaded=true;}catch(e){root.message="Character data could not be loaded";root.failed=true;}}}
 property var statusReader:FileView {path:root.dataDir+"/service.json";watchChanges:true;onFileChanged:reload();onLoaded:{try{root.service=JSON.parse(text());}catch(e){}}}
 property var worker:Process {
  property string action:"";property bool received:false
  stdout:StdioCollector {onStreamFinished:{try{let d=JSON.parse(text);worker.received=true;root.failed=!!d.error;root.message=d.error || d.message || (worker.action==="state"?"":"Saved");if(!root.failed){reader.reload();root.succeeded(worker.action);}}catch(e){root.failed=true;root.message="No valid response from Nova Character";}}}
  onExited:(code,status)=>{if(!received){root.failed=true;root.message="Nova Character could not start. Check the service or try again.";}}
 }
}
