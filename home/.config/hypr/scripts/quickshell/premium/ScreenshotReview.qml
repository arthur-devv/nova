import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"
Panel {
 id:root;title:"Screenshot";subtitle:copied?"Copied automatically — save or annotate below":"Save or annotate your capture";headerIcon:"tools";accentColor:theme.blue
 property string activeMode:""
 property string error:""
 property string lastSaved:""
 property string action:"state"
 property bool copied:false
 property bool refreshQueued:false
 property string backend:Quickshell.env("HOME")+"/.config/hypr/scripts/aurora-screenshot.py"
 function run(kind){if(worker.running){if(kind==="state")refreshQueued=true;return;}action=kind;error="";worker.capturePath=activeMode;worker.command=["python3",backend,kind].concat(kind==="state"?(activeMode?[activeMode]:[]):kind==="folder"?[folder.text]:[activeMode,folder.text]);worker.running=true;}
 Component.onCompleted:run("state")
 onActiveModeChanged:{lastSaved="";error="";copied=false;refreshQueued=true;if(!worker.running)Qt.callLater(()=>root.run("state"));}
 Process{id:worker;property string capturePath:"";onExited:{if(root.refreshQueued){root.refreshQueued=false;Qt.callLater(()=>root.run("state"));}}stdout:StdioCollector{onStreamFinished:{if(worker.capturePath!==root.activeMode)return;try{let d=JSON.parse(text);root.error=d.error||d.copyError||"";if(d.copied!==undefined)root.copied=d.copied;if(d.saveFolder)folder.text=d.saveFolder;if(d.message)AuroraFeedback.show(d.message);if(d.saved)root.lastSaved=d.saved;if(d.editorOpened)root.close();}catch(e){root.error="Screenshot action unavailable. Try again.";}}}}
 ColumnLayout{anchors.fill:parent;spacing:14
 Rectangle{Layout.fillWidth:true;Layout.fillHeight:true;color:root.theme.crust;radius:root.theme.radiusCard;border.width:1;border.color:root.theme.outline
 Image{id:preview;objectName:"screenshotPreview";anchors.fill:parent;anchors.margins:8;source:root.activeMode?"file://"+root.activeMode:"";fillMode:Image.PreserveAspectFit;asynchronous:true;Accessible.name:"Screenshot preview"}
 Text{anchors.centerIn:parent;visible:preview.status===Image.Error;text:"Preview unavailable";color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeBody}
 }
 PanelNotice{Layout.fillWidth:true;text:root.error?root.error:root.copied?"Copied at capture. Paste with Ctrl+V, or use Copy again to refresh the clipboard.":"Your capture is ready. Use Copy to put it on the clipboard.";error:root.error!==""}
 Text{Layout.fillWidth:true;text:"Save folder";color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(12)}
 RowLayout{Layout.fillWidth:true
 AuroraTextField{id:folder;Layout.fillWidth:true;placeholderText:Quickshell.env("HOME")+"/Pictures/Screenshots";Accessible.name:"Screenshot save folder";onAccepted:root.run("folder")}
 PanelButton{label:"Use folder";enabled:!worker.running;onClicked:root.run("folder")}
 }
 Text{Layout.fillWidth:true;visible:root.lastSaved!=="";text:"Saved to "+root.lastSaved;textFormat:Text.PlainText;wrapMode:Text.WrapAnywhere;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(12)}
 RowLayout{Layout.fillWidth:true
 PanelButton{objectName:"screenshotCopy";Layout.fillWidth:true;label:root.copied?"Copy again":"Copy";accented:!root.copied;enabled:!!root.activeMode&&!worker.running;onClicked:root.run("copy")}
 PanelButton{objectName:"screenshotSave";Layout.fillWidth:true;label:"Save";accented:root.copied;enabled:!!root.activeMode&&!worker.running;onClicked:root.run("save")}
 PanelButton{Layout.fillWidth:true;label:"Annotate";enabled:!!root.activeMode&&!worker.running;onClicked:root.run("annotate")}
 }
 Text{Layout.fillWidth:true;text:"Add arrows, text, highlighting or blur. Annotation changes copy automatically.";wrapMode:Text.WordWrap;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(12)}
 }
}
