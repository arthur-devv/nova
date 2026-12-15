import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../"
Panel {
 activityPending: root.busy
 id:root;title:"Workspace sessions";subtitle:"";headerIcon:"displays"
 property var sessions:[];property var windows:[];property var monitors:[];property var outputs:[];property var workspaceNames:({})
 property var previewRows:[];property string soundOutput:"";property string originalName:"";property string sessionName:"";property string mode:"list";property string message:"";property string deleteName:"";property bool soundAvailable:true
 readonly property bool dirty: mode==="edit"
 readonly property bool busy: request.busy
 function reset(){if(!busy){mode="list";message="";}}
 function updateWindow(i,patch){let rows=windows.slice();rows[i]=Object.assign({},rows[i],patch);windows=rows;}
 function sessionTint(name){let n=name.toLowerCase();return /study|learn/.test(n)?"#e6bd84":/music|media/.test(n)?"#8cc8ba":/cod|work/.test(n)?root.theme.blue:"#b4a1ed";}
 function displaysFor(session){return [...new Set(session.windows.map(w=>{let m=monitors.find(m=>w.monitor.serial&&m.serial===w.monitor.serial)||monitors.find(m=>m.name===w.monitor.name);return m?m.name:"Display fallback";}))].join(" · ");}
 function edit(session){originalName=session.name;sessionName=session.name;windows=session.windows.map(w=>Object.assign({},w,{enabled:true}));workspaceNames=Object.assign({},session.workspaceNames||{});soundOutput=session.soundOutput||"";mode="edit";message="";}
 readonly property var monitorChoices:[{name:"",serial:"",label:"Connected monitor fallback"}].concat(monitors)
 readonly property var soundChoices:[{name:"",label:"Keep current sound output"}].concat(outputs)
 readonly property var sessionSpaces:[...new Set(windows.filter(w=>w.enabled!==false).map(w=>w.workspace))].sort((a,b)=>a-b)
 Component.onCompleted:request.run("state")
 AuroraRequest{id:request;script:"aurora-sessions.py";onCompleted:d=>{
 if(d.sessions)root.sessions=d.sessions;if(d.monitors)root.monitors=d.monitors;if(d.outputs)root.outputs=d.outputs;
 if(d.windows){root.windows=d.windows.map(w=>Object.assign({},w,{enabled:true}));root.soundOutput=d.soundOutput||"";root.workspaceNames=d.workspaceNames||{};root.mode="edit";}
 if(d.preview){root.previewRows=d.preview;root.soundAvailable=d.soundAvailable;root.mode="preview";}
 if(d.message){root.message=d.message;AuroraFeedback.show(d.message);}
 if(!d.error&&["save","delete","restore"].includes(request.action))root.mode="list";
 }}
 ColumnLayout{anchors.fill:parent;spacing:12
 RowLayout{Layout.fillWidth:true
 PanelButton{label:root.mode==="list"?"New session":"Back";enabled:!request.busy;accented:root.mode==="list";onClicked:{root.message="";if(root.mode==="list"){root.originalName="";root.sessionName="";request.run("capture");}else root.mode="list";}}
 Item{Layout.fillWidth:true}
 PanelButton{label:root.mode==="edit"?"Recapture open windows":"Refresh";enabled:!request.busy;onClicked:request.run(root.mode==="edit"?"capture":"state")}
 }
 Text{visible:request.busy||request.error!==""||root.message!=="";Layout.fillWidth:true;text:request.busy?(request.action==="restore"?"Opening apps and restoring your session…":"Loading…"):request.error||root.message;color:request.error?root.theme.red:root.theme.subtext0;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
 RowLayout{visible:root.mode==="edit";Layout.fillWidth:true
 AuroraTextField{id:nameField;Layout.fillWidth:true;text:root.sessionName;placeholderText:"Session name, e.g. Coding";Accessible.name:"Workspace session name";onTextEdited:root.sessionName=text}
 PanelButton{label:"Save session";accented:true;enabled:root.sessionName.trim().length>0&&root.windows.some(w=>w.enabled!==false)&&!request.busy;onClicked:request.run("save",[root.sessionName,JSON.stringify({windows:root.windows,workspaceNames:root.workspaceNames,soundOutput:root.soundOutput,originalName:root.originalName})])}
 }
 ScrollView{id:scroll;Layout.fillWidth:true;Layout.fillHeight:true;contentWidth:availableWidth-12;clip:true;ScrollBar.vertical:MenuScrollBar{}
 ColumnLayout{width:scroll.contentWidth;spacing:12
 ColumnLayout{visible:root.mode==="list";Layout.fillWidth:true;spacing:14
 RowLayout{Layout.fillWidth:true
 Text{Layout.fillWidth:true;text:"Your sessions";color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(22);font.weight:Font.DemiBold}
 Text{text:root.sessions.length+" saved";color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
 }
 Text{Layout.fillWidth:true;text:"Preview a saved session before restoring it. Review changes before updating.";wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
 GridLayout{Layout.fillWidth:true;columns:width>720?2:1;columnSpacing:14;rowSpacing:14
 Repeater{model:root.sessions
 Rectangle{id:sessionCard;required property var modelData;Layout.fillWidth:true;Layout.alignment:Qt.AlignTop;Layout.preferredWidth:360;implicitHeight:sessionContent.implicitHeight+32;radius:root.theme.radiusCard;color:root.theme.surface0;border.width:1;border.color:root.theme.outline
 ColumnLayout{id:sessionContent;x:16;y:16;width:parent.width-32;spacing:12
 RowLayout{Layout.fillWidth:true;spacing:10
 Rectangle{width:36;height:36;radius:root.theme.radiusControl;color:"transparent";AuroraIcon{anchors.centerIn:parent;width:22;height:22;iconName:"displays"}}
 ColumnLayout{Layout.fillWidth:true;spacing:4
 Text{Layout.fillWidth:true;text:sessionCard.modelData.name;textFormat:Text.PlainText;color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(19);font.weight:Font.DemiBold;elide:Text.ElideRight}
 Text{Layout.fillWidth:true;text:sessionCard.modelData.windows.length+" app"+(sessionCard.modelData.windows.length===1?"":"s")+" · workspaces "+[...new Set(sessionCard.modelData.windows.map(w=>w.workspace))].join(", ");elide:Text.ElideRight;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
 }
 }
 Rectangle{Layout.fillWidth:true;implicitHeight:1;color:root.theme.outline}
 Repeater{model:sessionCard.modelData.windows.slice(0,4)
 RowLayout{required property var modelData;Layout.fillWidth:true;spacing:8
 Image{width:20;height:20;source:{let app=DesktopEntries.heuristicLookup(parent.modelData.class);return app?Quickshell.iconPath(app.icon,true):"";}fillMode:Image.PreserveAspectFit}
 Text{Layout.fillWidth:true;text:parent.modelData.class;textFormat:Text.PlainText;elide:Text.ElideRight;color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
 Text{text:"Workspace "+parent.modelData.workspace;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(11)}
 }}
 Text{visible:sessionCard.modelData.windows.length>4;text:"+ "+(sessionCard.modelData.windows.length-4)+" more apps";color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
 Text{Layout.fillWidth:true;text:root.displaysFor(sessionCard.modelData);elide:Text.ElideRight;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
 Text{Layout.fillWidth:true;text:sessionCard.modelData.soundOutput?"Preferred sound output saved":"Keeps current sound output";elide:Text.ElideRight;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
 RowLayout{Layout.fillWidth:true
 PanelButton{label:"Preview & restore";accented:true;Layout.fillWidth:true;enabled:!request.busy;onClicked:{root.sessionName=sessionCard.modelData.name;request.run("preview",[root.sessionName]);}}
 PanelButton{label:"Edit";quiet:true;enabled:!request.busy;onClicked:root.edit(sessionCard.modelData)}
 }
 PanelButton{label:"Update from current arrangement";Layout.fillWidth:true;quiet:true;enabled:!request.busy;onClicked:{root.edit(sessionCard.modelData);request.run("capture");}}
 RowLayout{Layout.fillWidth:true
 Text{Layout.fillWidth:true;text:sessionCard.modelData.updatedAt?"Updated "+new Date(sessionCard.modelData.updatedAt).toLocaleDateString():"Saved setup";color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(11)}
 PanelButton{label:"Delete";quiet:true;enabled:!request.busy;onClicked:root.deleteName=sessionCard.modelData.name}
 }
 RowLayout{visible:root.deleteName===sessionCard.modelData.name;Layout.fillWidth:true
 Text{Layout.fillWidth:true;text:"Delete this saved session?";wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
 PanelButton{label:"Delete";dangerous:true;enabled:!request.busy;onClicked:{request.run("delete",[root.deleteName]);root.deleteName="";}}
 PanelButton{label:"Cancel";quiet:true;onClicked:root.deleteName=""}
 }
 }}
 }
 }
 Rectangle{visible:root.sessions.length===0;Layout.fillWidth:true;implicitHeight:160;radius:root.theme.radiusCard;color:root.theme.mantle
 ColumnLayout{anchors.fill:parent;anchors.margins:24;spacing:12
 Text{text:"No saved sessions";color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(20);font.weight:Font.DemiBold}
 Text{Layout.fillWidth:true;text:"Arrange your apps, choose New session, then review and save the setup.";wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody}
 }
 }
 }
 ColumnLayout{visible:root.mode==="edit";Layout.fillWidth:true;spacing:12
 Text{Layout.fillWidth:true;text:"Choose apps and destinations. Uncheck an app to leave it out of this session.";wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
 Repeater{model:root.windows
 Rectangle{id:editCard;required property var modelData;required property int index;Layout.fillWidth:true;implicitHeight:editContent.implicitHeight+24;radius:root.theme.radiusCard;color:root.theme.surface0
 ColumnLayout{id:editContent;x:12;y:12;width:parent.width-24;spacing:10
 PanelCheckBox{Layout.fillWidth:true;text:editCard.modelData.title;checked:editCard.modelData.enabled!==false;onToggled:root.updateWindow(editCard.index,{enabled:checked})}
 RowLayout{Layout.fillWidth:true;enabled:editCard.modelData.enabled!==false
 Text{text:"Workspace";color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
 SpinBox{from:1;to:999;value:editCard.modelData.workspace;editable:true;Accessible.name:"Destination workspace";onValueModified:root.updateWindow(editCard.index,{workspace:value})}
 AuroraComboBox{Layout.fillWidth:true;model:root.monitorChoices;textRole:"label";currentIndex:Math.max(0,root.monitorChoices.findIndex(m=>m.serial&&m.serial===editCard.modelData.monitor.serial));Accessible.name:"Destination display";onActivated:root.updateWindow(editCard.index,{monitor:{name:root.monitorChoices[currentIndex].name,serial:root.monitorChoices[currentIndex].serial}})}
 }
 PanelCheckBox{text:"Keep floating size and position";checked:editCard.modelData.floating;enabled:editCard.modelData.enabled!==false;onToggled:root.updateWindow(editCard.index,{floating:checked})}
 Text{visible:!editCard.modelData.appId;Layout.fillWidth:true;text:"This app needs to be open before restoring the session.";color:root.theme.yellow;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight}
 }}
 }
 Text{text:"Workspace names";color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(16);font.weight:Font.DemiBold}
 Repeater{model:root.sessionSpaces
 RowLayout{required property int modelData;Layout.fillWidth:true
 Text{text:String(modelData);color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail;Layout.preferredWidth:30}
 AuroraTextField{Layout.fillWidth:true;text:root.workspaceNames[String(parent.modelData)]||"";placeholderText:"Optional name";onEditingFinished:{let names=Object.assign({},root.workspaceNames);names[String(parent.modelData)]=text.trim();root.workspaceNames=names;}}
 }}
 Text{text:"Session sound output";color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(16);font.weight:Font.DemiBold}
 AuroraComboBox{Layout.fillWidth:true;model:root.soundChoices;textRole:"label";currentIndex:Math.max(0,root.soundChoices.findIndex(o=>o.name===root.soundOutput));onActivated:root.soundOutput=root.soundChoices[currentIndex].name}
 }
 ColumnLayout{visible:root.mode==="preview";Layout.fillWidth:true;spacing:12
 Text{text:root.sessionName;textFormat:Text.PlainText;color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(22);font.weight:Font.DemiBold}
 Repeater{model:[...new Set(root.previewRows.map(w=>w.targetMonitor))]
 Rectangle{id:monitorPreview;required property string modelData;Layout.fillWidth:true;implicitHeight:190;radius:root.theme.radiusCard;color:root.theme.mantle;border.width:1;border.color:root.theme.outline
 Text{x:14;y:12;text:monitorPreview.modelData;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
 Item{x:14;y:40;width:parent.width-28;height:136;clip:true
 Repeater{model:root.previewRows.filter(w=>w.targetMonitor===monitorPreview.modelData)
 Rectangle{required property var modelData;x:Math.max(0,modelData.geometry[0])*parent.width;y:Math.max(0,modelData.geometry[1])*parent.height;width:Math.max(32,Math.min(1,modelData.geometry[2])*parent.width);height:Math.max(24,Math.min(1,modelData.geometry[3])*parent.height);radius:4;color:Qt.alpha(root.theme.blue,.18);border.width:1;border.color:Qt.alpha(root.theme.blue,.6)
 Text{anchors.fill:parent;anchors.margins:6;text:modelData.class+" · "+modelData.workspace;color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(11);elide:Text.ElideRight;textFormat:Text.PlainText}
 }}
 }}
 }
 Repeater{model:root.previewRows
 Text{required property var modelData;Layout.fillWidth:true;text:modelData.class+" → workspace "+modelData.workspace+" · "+modelData.targetMonitor+" · "+modelData.status+(modelData.monitorMissing?" · display fallback":"");textFormat:Text.PlainText;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:modelData.monitorMissing||modelData.status.includes('manually')?root.theme.yellow:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
 }
 Text{visible:!root.soundAvailable;Layout.fillWidth:true;text:"Saved sound output is disconnected. Your current output will be kept.";wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.yellow;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
 PanelCheckBox{id:reopen;checked:true;text:"Reopen selected apps that are not running"}
 PanelCheckBox{id:exact;checked:false;text:"Restore exact positions as floating windows"}
 PanelButton{label:"Restore this session";accented:true;enabled:!request.busy;onClicked:request.run("restore",[root.sessionName,reopen.checked?"reopen":"existing",exact.checked?"exact":"tiling"])}
 }
 }
 }
 Text{Layout.fillWidth:true;text:"Other apps stay open. Tiled windows follow the workspace layout; floating windows keep their saved geometry. Missing displays use a connected monitor.";wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
 }
}
