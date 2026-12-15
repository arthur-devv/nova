import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../"
Panel {
 activityPending: request.busy
 id:root;title:"Displays";subtitle:"Arrange physical screens, choose modes and save profiles";headerIcon:"displays"
 property var draft:[];property var profiles:[];property int selected:0;property string pending:"";property int seconds:0;property string message:""
 readonly property var current:draft[selected]||null
 property var savedDraft:[]
 function draftSignature(rows){return JSON.stringify(rows.map(m=>[m.name,m.width,m.height,m.rate,m.x,m.y,m.scale,m.transform]));}
 readonly property bool dirty: draftSignature(draft)!==draftSignature(savedDraft)
 readonly property bool busy: request.busy || pending!==""
 function reset(){if(busy)return;draft=savedDraft.map(m=>Object.assign({},m));message="";}
 function update(index,patch){let rows=draft.slice();rows[index]=Object.assign({},rows[index],patch);draft=rows;}
 function dimensions(m){return {w:(m.transform%2?m.height:m.width)/m.scale,h:(m.transform%2?m.width:m.height)/m.scale};}
 readonly property real leftEdge:Math.min(0,...draft.map(m=>m.x))
 readonly property real topEdge:Math.min(0,...draft.map(m=>m.y))
 readonly property real worldWidth:Math.max(1,...draft.map(m=>m.x+dimensions(m).w))-leftEdge
 readonly property real worldHeight:Math.max(1,...draft.map(m=>m.y+dimensions(m).h))-topEdge
 readonly property real mapScale:Math.min((map.width-32)/worldWidth,(map.height-32)/worldHeight)
 function place(index,x,y){let m=draft[index];let d=dimensions(m);for(let n of draft){if(n===m)continue;let s=dimensions(n);for(let edge of [n.x,n.x+s.w,n.x-d.w])if(Math.abs(x-edge)<140)x=edge;for(let edge of [n.y,n.y+s.h,n.y-d.h])if(Math.abs(y-edge)<140)y=edge;}update(index,{x:Math.round(x),y:Math.round(y)});}
 Component.onCompleted:request.run("state")
 AuroraRequest{id:request;script:"aurora-displays.py";onCompleted:d=>{if(d.monitors&&["state","keep","revert"].includes(request.action)){root.draft=d.monitors;root.savedDraft=d.monitors.map(m=>Object.assign({},m));root.selected=Math.min(root.selected,root.draft.length-1);}if(d.profiles)root.profiles=d.profiles;if(d.draft)root.draft=d.draft;if(d.pending!==undefined){root.pending=d.pending;root.seconds=d.secondsRemaining||0;}if(d.message){root.message=d.message;AuroraFeedback.show(d.message);}if(!d.error&&['keep','revert'].includes(request.action)){root.pending='';root.seconds=0;}}}
 Timer{interval:1000;running:root.pending!=='';repeat:true;onTriggered:{if(root.seconds>0)root.seconds--;else if(!request.busy)request.run('state');}}
 ColumnLayout{anchors.fill:parent;spacing:12
 Rectangle{id:map;Layout.fillWidth:true;Layout.preferredHeight:210;radius:root.theme.radiusCard;color:root.theme.mantle;border.width:1;border.color:root.theme.outline;clip:true
 Repeater{model:root.draft
 Rectangle{id:screenCard;required property var modelData;required property int index
 x:16+(modelData.x-root.leftEdge)*root.mapScale;y:16+(modelData.y-root.topEdge)*root.mapScale;width:root.dimensions(modelData).w*root.mapScale;height:root.dimensions(modelData).h*root.mapScale
 radius:root.theme.radiusControl;color:root.selected===index?root.theme.selection:root.theme.surface0;border.width:root.selected===index?2:1;border.color:root.selected===index?root.theme.blue:root.theme.outline
 Column{anchors.centerIn:parent;spacing:5
 Text{anchors.horizontalCenter:parent.horizontalCenter;text:screenCard.modelData.name;color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(13)}
 Text{anchors.horizontalCenter:parent.horizontalCenter;text:screenCard.modelData.width+' × '+screenCard.modelData.height;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(10)}
 }
 MouseArea{anchors.fill:parent;enabled:root.pending===''&&!request.busy;drag.target:parent;drag.threshold:4;onPressed:root.selected=screenCard.index;onReleased:root.place(screenCard.index,(screenCard.x-16)/root.mapScale+root.leftEdge,(screenCard.y-16)/root.mapScale+root.topEdge)}
 }
 }
 }
 Text{Layout.fillWidth:true;text:'Drag screens into their physical arrangement. Edges snap together; overlapping screens cannot be applied.';wrapMode:Text.WordWrap;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(12)}
 ScrollView{id:scroll;Layout.fillWidth:true;Layout.fillHeight:true;contentWidth:availableWidth-12;clip:true;ScrollBar.vertical:MenuScrollBar{}
 ColumnLayout{width:scroll.contentWidth;spacing:12;enabled:root.pending===''
 AuroraComboBox{Layout.fillWidth:true;model:root.draft;textRole:'description';currentIndex:root.selected;onActivated:root.selected=currentIndex}
 Text{Layout.fillWidth:true;text:root.current?root.current.name+' · '+root.current.serial:'No connected displays';color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(12);elide:Text.ElideRight}
 Text{text:'Resolution & refresh rate';color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(14);font.weight:Font.DemiBold}
 AuroraComboBox{Layout.fillWidth:true;model:root.current?root.current.modes:[];currentIndex:root.current?root.current.modes.findIndex(m=>m.startsWith(root.current.width+'x'+root.current.height+'@')&&Math.abs(parseFloat(m.split('@')[1])-root.current.rate)<.05):-1;onActivated:{let match=currentText.match(/(\d+)x(\d+)@([\d.]+)/);if(match)root.update(root.selected,{width:Number(match[1]),height:Number(match[2]),rate:Number(match[3])});}}
 RowLayout{Layout.fillWidth:true
 ColumnLayout{Layout.fillWidth:true
 Text{text:'Scale';color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(13)}
 AuroraComboBox{Layout.fillWidth:true;model:[{label:'100%',value:1},{label:'125%',value:1.25},{label:'150%',value:1.5},{label:'175%',value:1.75},{label:'200%',value:2}];textRole:'label';currentIndex:root.current?model.findIndex(v=>v.value===root.current.scale):0;onActivated:root.update(root.selected,{scale:model[currentIndex].value})}
 }
 ColumnLayout{Layout.fillWidth:true
 Text{text:'Rotation';color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(13)}
 AuroraComboBox{Layout.fillWidth:true;model:['Normal','90°','180°','270°'];currentIndex:root.current?root.current.transform:0;onActivated:root.update(root.selected,{transform:currentIndex})}
 }
 }
 RowLayout{Layout.fillWidth:true
 Text{text:'Position';color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(13)}
 AuroraTextField{id:xField;Layout.fillWidth:true;text:root.current?String(root.current.x):'0';placeholderText:'X';Accessible.name:'Display horizontal position';onEditingFinished:if(root.current&&isFinite(Number(text)))root.update(root.selected,{x:Number(text)})}
 AuroraTextField{id:yField;Layout.fillWidth:true;text:root.current?String(root.current.y):'0';placeholderText:'Y';Accessible.name:'Display vertical position';onEditingFinished:if(root.current&&isFinite(Number(text)))root.update(root.selected,{y:Number(text)})}
 }
 Text{text:'Saved display profiles';color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(16);font.weight:Font.DemiBold}
 RowLayout{Layout.fillWidth:true
 AuroraTextField{id:profileName;Layout.fillWidth:true;placeholderText:'Profile name, e.g. All screens'}
 PanelButton{label:'Save profile';enabled:profileName.text.trim()!==''&&!request.busy;onClicked:request.run('save-profile',[profileName.text,JSON.stringify(root.draft)])}
 }
 Repeater{model:root.profiles
 RowLayout{required property var modelData;Layout.fillWidth:true
 Text{Layout.fillWidth:true;text:modelData.name;textFormat:Text.PlainText;color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(14);elide:Text.ElideRight}
 PanelButton{label:'Preview';enabled:!request.busy;onClicked:request.run('load-profile',[parent.modelData.name])}
 PanelButton{label:'Delete';quiet:true;enabled:!request.busy;onClicked:request.run('delete-profile',[parent.modelData.name])}
 }}
 PanelButton{label:'Brightness & identify displays';quiet:true;onClicked:root.open('desktopsettings','displays')}
 }
 }
 Text{visible:request.error!==''||root.message!=='';Layout.fillWidth:true;text:request.error||root.message;wrapMode:Text.WordWrap;color:request.error?root.theme.red:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(13)}
 RowLayout{Layout.fillWidth:true
 Text{Layout.fillWidth:true;text:root.pending!==''?'Reverting in '+root.seconds+' seconds':request.busy?'Updating displays…':'Preview first. Changes are saved only when you keep them.';color:root.theme.subtext0;wrapMode:Text.WordWrap;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(12)}
 PanelButton{label:root.pending!==''?'Revert':'Reset';enabled:!request.busy;onClicked:request.run(root.pending!==''?'revert':'state',root.pending!==''?[root.pending]:[])}
 PanelButton{label:root.pending!==''?'Keep arrangement':'Apply preview';accented:true;enabled:root.draft.length>0&&!request.busy;onClicked:request.run(root.pending!==''?'keep':'preview',[root.pending!==''?root.pending:JSON.stringify(root.draft)])}
 }
 }
}
