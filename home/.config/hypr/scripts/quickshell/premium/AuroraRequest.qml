import QtQuick
import Quickshell
import Quickshell.Io
QtObject {
 id:root
 property string script:""
 property bool busy:false
 property var data:({})
 property string error:""
 property string action:""
 property var lastArguments:[]
 signal completed(var value)
 function run(kind,args){
  if(busy)return false;
  busy=true;action=kind;lastArguments=(args||[]).slice();error="";data=({});
  worker.command=["python3",(Quickshell.env("AURORA_SCRIPT_ROOT")||(Quickshell.env("HOME")+"/.config/hypr/scripts"))+"/"+script,kind].concat(lastArguments);
  worker.running=true;return true;
 }
 function retry(){return action!=="" && run(action,lastArguments);}
 function finish(code){
  let result;
  try {result=JSON.parse(output.text);if(!result || typeof result!=="object" || Array.isArray(result))throw Error("Invalid response");}
  catch(e){result={error:code===0?"Could not read this action’s result. Refresh and try again.":"This action could not be completed. Try again."};}
  if(code!==0){result.error=result.error||"This action could not be completed. Try again.";delete result.message;}
  data=result;error=result.error||"";busy=false;completed(result);
 }
 property var worker:Process {
  id:worker
  stdout:StdioCollector{id:output}
  onExited:(code,status)=>{Qt.callLater(()=>{if(root)root.finish(code)});}
 }
}
