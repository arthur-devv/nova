import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../"
Panel {
 activityPending: moveRequest.busy
 id:root;title:"Window overview";subtitle:"";headerIcon:"displays"
 property bool showEmpty:false
 property string initialQuery:""
 readonly property string currentQuery:search.text
 readonly property var workspaceIds:{let ids=Hyprland.workspaces.values.map(w=>w.id).filter(id=>id>0);if(!ids.length)ids=[1];for(let w of WindowIndex.windows)if(w.workspace>0&&!ids.includes(w.workspace))ids.push(w.workspace);return ids.sort((a,b)=>a-b);}
 readonly property var groups:workspaceIds.map(id=>({id:id,windows:WindowIndex.inWorkspace(id).filter(w=>(w.title+' '+w.app).toLowerCase().includes(search.text.toLowerCase()))})).filter(g=>g.windows.length||(root.showEmpty&&!search.text))
 readonly property var destinations:workspaceIds.map(id=>({id:String(id),label:String(id)+(AuroraControl.workspaceName(id)?' · '+AuroraControl.workspaceName(id):'')}))
 readonly property var keyboardWindows:groups.reduce((all,group)=>all.concat(group.windows),[])
 property int keyboardIndex:-1
 onCurrentQueryChanged:keyboardIndex=-1
 function focusIndex(index){
  if(!keyboardWindows.length)return;
  keyboardIndex=Math.max(0,Math.min(keyboardWindows.length-1,index));
  const name="overviewWindow:"+keyboardWindows[keyboardIndex].address;
  function find(item){if(item.objectName===name)return item;for(let child of item.children||[]){let found=find(child);if(found)return found;}return null;}
  const button=find(root);
  if(button){button.forceActiveFocus(Qt.TabFocusReason);const p=button.mapToItem(scroll.contentItem,0,0);scroll.contentItem.contentY=Math.max(0,Math.min(p.y-12,Math.max(0,scroll.contentItem.contentHeight-scroll.height)));}
 }
 function focusWindow(address){root.close();WindowIndex.focus(address);}
 function move(address,workspace,monitor){if(moveRequest.busy)return;moveRequest.run(address,[String(workspace),monitor||'']);}
 Component.onCompleted:{WindowIndex.refresh();search.text=initialQuery;search.forceActiveFocus();}
 onActiveFocusChanged:if(activeFocus)Qt.callLater(()=>search.forceActiveFocus())
 AuroraRequest{id:moveRequest;script:"aurora-overview.py";onCompleted:d=>{if(d.message)AuroraFeedback.show(d.message);WindowIndex.refresh();}}
 ColumnLayout{anchors.fill:parent;spacing:12
 RowLayout{Layout.fillWidth:true
 AuroraTextField{id:search;objectName:"overviewSearch";clearButtonEnabled:true;Layout.fillWidth:true;placeholderText:"Find a window or app…";Accessible.name:"Find open windows";Keys.onDownPressed:event=>{root.focusIndex(0);event.accepted=true};Keys.onUpPressed:event=>{root.focusIndex(root.keyboardWindows.length-1);event.accepted=true}}
 PanelButton{label:root.showEmpty?"Hide empty":"Show empty";quiet:true;onClicked:root.showEmpty=!root.showEmpty}
 }
 RowLayout{Layout.fillWidth:true;spacing:10
 Repeater{model:Hyprland.monitors.values
 Rectangle{id:displayTarget;required property var modelData;Layout.fillWidth:true;implicitHeight:46;radius:root.theme.radiusControl;color:displayDrop.containsDrag?root.theme.selection:root.theme.surface0;border.width:1;border.color:displayDrop.containsDrag?root.theme.blue:root.theme.outline
 Text{anchors.centerIn:parent;text:displayTarget.modelData.name;color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody}
 DropArea{id:displayDrop;anchors.fill:parent;keys:['aurora-window'];onDropped:drop=>{root.move(drop.source.windowAddress,1,displayTarget.modelData.name);drop.acceptProposedAction();}}
 }}
 }
 Text{visible:moveRequest.error!=='';Layout.fillWidth:true;text:moveRequest.error;color:root.theme.red;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody}
 ScrollView{id:scroll;Layout.fillWidth:true;Layout.fillHeight:true;contentWidth:availableWidth-12;clip:true;ScrollBar.vertical:MenuScrollBar{}
 ColumnLayout{width:scroll.contentWidth;spacing:14
 Repeater{model:root.groups
 Rectangle{id:group;required property var modelData;Layout.fillWidth:true;implicitHeight:groupBody.implicitHeight+24;radius:root.theme.radiusCard;color:workspaceDrop.containsDrag?root.theme.selection:root.theme.mantle;border.width:workspaceDrop.containsDrag?2:0;border.color:root.theme.blue
 DropArea{id:workspaceDrop;anchors.fill:parent;keys:['aurora-window'];onDropped:drop=>{root.move(drop.source.windowAddress,group.modelData.id,'');drop.acceptProposedAction();}}
 ColumnLayout{id:groupBody;x:12;y:12;width:parent.width-24;spacing:10
 RowLayout{Layout.fillWidth:true
 Text{Layout.fillWidth:true;text:'Workspace '+group.modelData.id+(AuroraControl.workspaceName(group.modelData.id)?' · '+AuroraControl.workspaceName(group.modelData.id):'');color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(15);font.weight:Font.DemiBold;elide:Text.ElideRight}
 PanelButton{label:'Switch';quiet:true;implicitHeight:40;onClicked:{root.close();WindowIndex.switchWorkspace(group.modelData.id,Screen.name);}}
 }
 GridLayout{Layout.fillWidth:true;columns:Math.max(1,Math.floor(width/240));columnSpacing:12;rowSpacing:12
 Repeater{model:group.modelData.windows
 ColumnLayout{id:card;required property var modelData;Layout.fillWidth:true;Layout.preferredWidth:240;Layout.maximumWidth:360;Layout.alignment:Qt.AlignLeft|Qt.AlignTop;spacing:6
 Button{id:windowButton;objectName:"overviewWindow:"+card.modelData.address;hoverEnabled:true;
 readonly property int resultIndex:root.keyboardWindows.findIndex(w=>w.address===card.modelData.address)
 Accessible.description:"Enter switches to this window. Arrow keys browse results."
 Keys.onReturnPressed:event=>{clicked();event.accepted=true}
 Keys.onEnterPressed:event=>{clicked();event.accepted=true}
 Keys.onPressed:event=>{
  if([Qt.Key_Down,Qt.Key_Right].includes(event.key)){root.focusIndex(resultIndex+1);event.accepted=true;}
  else if([Qt.Key_Up,Qt.Key_Left].includes(event.key)){if(resultIndex===0)search.forceActiveFocus();else root.focusIndex(resultIndex-1);event.accepted=true;}
  else if(event.key===Qt.Key_Home){root.focusIndex(0);event.accepted=true;}
  else if(event.key===Qt.Key_End){root.focusIndex(root.keyboardWindows.length-1);event.accepted=true;}
 }
 Layout.fillWidth:true;implicitHeight:160;padding:0;focusPolicy:Qt.StrongFocus;Accessible.name:'Switch to '+card.modelData.title;onClicked:root.focusWindow(card.modelData.address)
 background:Rectangle{radius:root.theme.radiusControl;color:windowButton.down?root.theme.surface1:windowButton.hovered?root.theme.selection:root.theme.surface0;border.width:windowButton.visualFocus?2:1;border.color:windowButton.visualFocus?root.theme.focusRing:windowButton.hovered?root.theme.hoverOutline:root.theme.outline;Behavior on color{ColorAnimation{duration:UiPreferences.reducedMotion?0:root.theme.motionFast}}}
 contentItem:Item{clip:true
 readonly property bool onScreen:{let tick=scroll.contentItem?scroll.contentItem.contentY:0;let p=windowButton.mapToItem(scroll,0,0);return root.visible&&p.y+windowButton.height>0&&p.y<scroll.height;}
 ScreencopyView{id:preview;anchors.centerIn:parent;width:parent.width;height:Math.min(parent.height,width*(sourceSize.width>0?sourceSize.height/sourceSize.width:.5625));captureSource:parent.onScreen?card.modelData.captureSource:null;constraintSize:Qt.size(width,height);live:parent.onScreen;paintCursor:false}
 Image{anchors.centerIn:parent;width:42;height:42;visible:!preview.hasContent;source:{let app=DesktopEntries.heuristicLookup(card.modelData.app);return app?Quickshell.iconPath(app.icon,true):'';}fillMode:Image.PreserveAspectFit}
 Text{anchors.bottom:parent.bottom;anchors.horizontalCenter:parent.horizontalCenter;anchors.bottomMargin:8;visible:!preview.hasContent;text:'Preview unavailable';color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail}
 MouseArea{id:grab;anchors.fill:parent;drag.target:ghost;drag.threshold:8;property bool moved:false
 onPressed:mouse=>{let p=mapToItem(root,mouse.x,mouse.y);ghost.x=p.x-110;ghost.y=p.y-40;ghost.windowAddress=card.modelData.address;ghost.caption=card.modelData.app;moved=false;}
 onPositionChanged:{if(drag.active)moved=true;root.dragActive=drag.active;}
 onReleased:{if(moved)ghost.Drag.drop();else root.focusWindow(card.modelData.address);root.dragActive=false;}
 onCanceled:root.dragActive=false
 }
 }
 }
 Text{Layout.fillWidth:true;text:card.modelData.title;textFormat:Text.PlainText;elide:Text.ElideRight;color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeBody}
 AuroraComboBox{enabled:!moveRequest.busy;Layout.fillWidth:true;model:root.destinations;textRole:'label';displayText:'Move to workspace…';Accessible.name:'Move '+card.modelData.app;onActivated:root.move(card.modelData.address,Number(root.destinations[currentIndex].id),'')}
 }
 }}
 Text{visible:group.modelData.windows.length===0;Layout.fillWidth:true;text:'Drop a window here';color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:root.theme.typeDetail}
 }
 }}
 MenuEmptyState{visible:root.groups.length===0;Layout.fillWidth:true;Layout.preferredHeight:240;iconName:'displays';title:root.currentQuery?'No matching windows':'No open windows';detail:root.currentQuery?'Try another app name or clear the search.':'Open an application to see it here.'}
 }
 }
 PanelButton{Layout.fillWidth:true;label:'Workspace sessions';onClicked:root.open('windowlayouts')}
 }
 Rectangle{id:ghost;parent:root;width:220;height:80;z:1000;radius:root.theme.radiusCard;color:root.theme.surface1;border.width:2;border.color:root.theme.blue;opacity:.92
 property string windowAddress:'';property string caption:''
 visible:Drag.active
 Drag.active:root.dragActive
 Drag.source:ghost;Drag.keys:['aurora-window'];Drag.hotSpot.x:110;Drag.hotSpot.y:40
 Text{anchors.centerIn:parent;text:ghost.caption;color:root.theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(15)}
 }
 property bool dragActive:false
}
