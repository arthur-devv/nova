import QtQuick
import QtQuick.Controls
Rectangle {
 id:root
 property Item previewButton: null
 property var workspaceModel
 property int activeIndex:0
 property bool activeVisible:true
 property bool animationReady:false
 readonly property real markerX:selection.x
 signal activateRequested(string workspaceId)
 signal menuRequested(string workspaceId)
 MenuTheme{id:defaultTones}
 property var barTheme: null
 readonly property var tones: barTheme || defaultTones
 property color activeColor: tones.blue
 implicitWidth:buttons.width+8;implicitHeight:34
 width:implicitWidth;height:implicitHeight;radius:10
 color:Qt.alpha(tones.crust,0.72)
 
 border.width:1;border.color:UiPreferences.highContrast?tones.outline:Qt.alpha(tones.text,0.06)
 Component.onCompleted:Qt.callLater(()=>root.animationReady=true)
 Repeater {
  model:root.workspaceModel
  Rectangle {
   required property int index
   readonly property var button:repeater.itemAt(index)
   x:4+index*43;y:2;width:40;height:30;radius:10
   color:button&&button.down?tones.surface1:button&&button.wsState==="occupied"?(button.hovered?tones.surface1:tones.surface0):button&&button.hovered?Qt.alpha(tones.text,0.095):"transparent"
   Behavior on color{ColorAnimation{duration:UiPreferences.reducedMotion?0:150;easing.type:Easing.OutCubic}}
  }
 }
 Rectangle {
  id:selection;objectName:"workspaceSelectionMarker"
  x:4+root.activeIndex*43;y:2;width:40;height:30;radius:10
  readonly property var activeButton:repeater.itemAt(root.activeIndex)
  color:activeButton&&activeButton.down?Qt.darker(root.activeColor,1.12):activeButton&&activeButton.hovered?Qt.lighter(root.activeColor,1.09):root.activeColor
  Behavior on color{ColorAnimation{duration:UiPreferences.reducedMotion?0:150;easing.type:Easing.OutCubic}}
  border.width:1;border.color:Qt.alpha(root.activeColor,0.55)
  visible:root.activeVisible
  Behavior on x{enabled:root.animationReady&&!UiPreferences.reducedMotion;NumberAnimation{duration:155;easing.type:Easing.OutCubic}}
 }
 Row {
  id:buttons;anchors.centerIn:parent;spacing:3
  Repeater {
   id:repeater;model:root.workspaceModel
   Button {
    id:entry;required property int index;required property string wsId;required property string wsState
    objectName:"workspaceButton-"+wsId
    width:40;height:30;padding:0;hoverEnabled:true;focusPolicy:Qt.StrongFocus
    Accessible.name:"Workspace "+wsId+" "+AuroraControl.workspaceName(wsId)+": "+wsState
    onHoveredChanged: {
        if (hovered && !down) root.previewButton = entry
        else if (root.previewButton === entry) root.previewButton = null
    }
    onPressed: root.previewButton = null
    onClicked:root.activateRequested(wsId)
    Keys.onMenuPressed:event=>{root.menuRequested(wsId);event.accepted=true}
    Keys.onPressed:event=>{if(event.key===Qt.Key_Menu||(event.key===Qt.Key_F10&&(event.modifiers&Qt.ShiftModifier))){root.menuRequested(wsId);event.accepted=true}}
    MouseArea{anchors.fill:parent;acceptedButtons:Qt.RightButton;onPressed:root.previewButton=null;onClicked:root.menuRequested(entry.wsId)}
    contentItem:Text {
     text:entry.wsId;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing
     font.pixelSize:UiPreferences.fontSize(14);font.weight:entry.wsState==="active"?Font.DemiBold:Font.Medium
     horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter
     color:entry.wsState==="active"?AuroraTheme.onAccent(root.activeColor):entry.wsState==="occupied"||entry.hovered?tones.text:tones.subtext1
     Behavior on color{ColorAnimation{duration:UiPreferences.reducedMotion?0:150;easing.type:Easing.OutCubic}}
    }
    background:Rectangle{radius:10;color:"transparent";border.width:entry.visualFocus?2:0;border.color:tones.focusRing}
   }
  }
 }
}
