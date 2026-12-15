import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"
import "../premium" as Premium
Premium.Panel {
 id:root;title:"Audio effects";subtitle:"Preview a preset or adjust bands, then apply";headerIcon:"sound";accentColor:theme.blue
 activityPending: worker.running || queue.length > 0
 property var bands:[0,0,0,0,0,0,0,0,0,0]
 property var savedBands:[0,0,0,0,0,0,0,0,0,0]
 property string preset:"Flat"
 property string savedPreset:"Flat"
 property bool pendingFromBackend:false
 property string message:""
 property bool failed:false
 property bool loaded:false
 property var queue:[]
 readonly property bool dirty:pendingFromBackend||JSON.stringify(bands)!==JSON.stringify(savedBands)
 readonly property string script:Quickshell.env("HOME")+"/.config/hypr/scripts/quickshell/music/equalizer.sh"
 readonly property var presets:({Flat:[0,0,0,0,0,0,0,0,0,0],Bass:[6,5,4,2,0,0,0,0,0,0],Treble:[0,0,0,0,0,1,2,3,4,5],Vocal:[-3,-2,-1,1,3,4,3,1,0,-1],Pop:[-1,1,3,3,1,0,1,2,2,1],Rock:[4,3,1,0,-1,0,1,3,4,4],Jazz:[2,2,1,2,-1,-1,0,1,2,3],Classic:[3,2,1,0,0,0,0,1,2,3]})
 function changeBand(index,value){let next=bands.slice();next[index]=Math.round(value);bands=next;preset="Custom";message="";}
 function refresh(){if(!worker.running){worker.action="get";worker.command=["bash",script,"get"];worker.running=true;}}
 function apply(){if(worker.running||!loaded)return;queue=bands.map((gain,i)=>["set_band",String(i+1),String(gain)]).concat([["apply"]]);message="Applying…";failed=false;advance();}
 function advance(){if(!queue.length){savedBands=bands.slice();message="";refresh();return;}let next=queue[0];queue=queue.slice(1);worker.action=next[0];worker.command=["bash",script].concat(next);worker.running=true;}
 Component.onCompleted:refresh()
 Process {id:worker;property string action:"get";onExited:(code,status)=>{if(code!==0){root.queue=[];root.failed=true;root.message="Could not update audio effects. Try Refresh.";}else if(action!=="get")Qt.callLater(root.advance);}
 stdout:StdioCollector {onStreamFinished:if(worker.action==="get"){try{let d=JSON.parse(text);let values=[];for(let i=1;i<=10;i++)values.push(Number(d["b"+i])||0);root.bands=values;root.savedBands=values.slice();root.preset=d.preset||"Custom";root.savedPreset=root.preset;root.pendingFromBackend=!!d.pending;root.loaded=true;}catch(e){root.failed=true;root.message="Could not read audio effects.";}}}}
 ColumnLayout {anchors.fill:parent;spacing:12
 Premium.MenuCard {Layout.fillWidth:true;Layout.preferredHeight:112;tinted:true;accent:root.accentColor
 ColumnLayout {anchors.fill:parent;spacing:12
 RowLayout {Layout.fillWidth:true
 Text {Layout.fillWidth:true;text:"Preset";font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeSection;color:root.theme.text;font.weight:Font.DemiBold}
 Text {text:root.dirty?"Unsaved changes":"Saved";font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail;color:root.theme.subtext0}
 }
 AuroraComboBox {objectName:"effectsPreset";Layout.fillWidth:true;model:Object.keys(root.presets).concat(["Custom"]);currentIndex:model.indexOf(root.preset);enabled:root.loaded&&!worker.running;Accessible.name:"Audio effects preset";onActivated:if(root.presets[currentText]){root.bands=root.presets[currentText].slice();root.preset=currentText;root.message="";}}
 }}
 Premium.MenuCard {Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumHeight:160;Layout.preferredHeight:260;padding:root.theme.spaceRow
 ColumnLayout {anchors.fill:parent;spacing:16
 Premium.SectionLabel {text:"Equalizer · decibels"}
 RowLayout {Layout.fillWidth:true;Layout.fillHeight:true;spacing:root.theme.spaceUnit;uniformCellSizes:true
 Repeater {model:["32","63","125","250","500","1k","2k","4k","8k","16k"]
 ColumnLayout {required property string modelData;required property int index;Layout.fillWidth:true;Layout.fillHeight:true;spacing:8
 Text {Layout.fillWidth:true;text:(root.bands[index]>0?"+":"")+root.bands[index];horizontalAlignment:Text.AlignHCenter;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail;color:root.theme.text}
 Slider {id:band;objectName:"effectsBand-"+index;Layout.alignment:Qt.AlignHCenter;Layout.fillHeight:true;Layout.fillWidth:true;Layout.minimumWidth:26;Layout.preferredWidth:30;Layout.minimumHeight:56;hoverEnabled:true;orientation:Qt.Vertical;from:-12;to:12;stepSize:1;value:root.bands[index];enabled:root.loaded&&!worker.running;focusPolicy:Qt.StrongFocus;Accessible.name:modelData+" hertz equalizer band";onMoved:root.changeBand(index,value)
 background:Rectangle {x:(band.width-width)/2;y:band.topPadding;width:6;height:band.availableHeight;radius:3;color:root.theme.surface2}
 handle:Rectangle {x:(band.width-width)/2;y:band.topPadding+band.visualPosition*(band.availableHeight-height);width:26;height:26;radius:13;color:band.pressed?Qt.darker(root.accentColor,1.12):band.hovered?Qt.lighter(root.accentColor,1.12):root.accentColor;Behavior on color {ColorAnimation {duration:root.theme.motionFast}} border.width:band.visualFocus?2:0;border.color:root.theme.text}
 }
 Text {Layout.fillWidth:true;text:modelData;horizontalAlignment:Text.AlignHCenter;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail;color:root.theme.subtext0}
 }
 }
 }
 }
 }
 Premium.PanelNotice {Layout.fillWidth:true;text:root.message;error:root.failed}
 RowLayout {Layout.fillWidth:true;spacing:root.theme.spaceSmall
 Premium.PanelButton {label:"Refresh";enabled:!worker.running;onClicked:root.refresh()}
 Premium.PanelButton {objectName:"effectsCancel";label:"Cancel";enabled:root.dirty&&!worker.running;onClicked:{root.bands=root.savedBands.slice();root.preset=root.savedPreset;root.message=root.pendingFromBackend?"Previously staged bands still need Apply.":"";}}
 Item {Layout.fillWidth:true}
 Premium.PanelButton {objectName:"effectsApply";label:worker.running?"Working…":"Apply";accented:true;accentColor:root.accentColor;enabled:root.loaded&&root.dirty&&!worker.running;onClicked:root.apply()}
 }
 }
}
