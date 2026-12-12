import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../"
import "../premium" as Premium
Premium.Panel {
 id:root;title:"Media";subtitle:"";headerIcon:"sound";accentColor:theme.blue
 readonly property var player:MediaService.player
 property string error:""
 Timer{interval:1000;running:root.visible&&!!root.player&&root.player.isPlaying;repeat:true;onTriggered:position.now=Date.now()}
 // Circular transport control, matching the top-bar media widget's buttons.
 component TransportButton:Button {
  id:control
  required property string iconName
  required property string label
  property bool accent:false
  readonly property int size:Math.round((accent?54:42)*UiPreferences.densityFactor)
  implicitWidth:size;implicitHeight:size
  padding:Math.round((accent?16:12)*UiPreferences.densityFactor)
  hoverEnabled:true;focusPolicy:Qt.StrongFocus;Accessible.name:label
  opacity:enabled?1:0.35
  scale:down?0.94:1
  Behavior on scale {NumberAnimation {duration:UiPreferences.reducedMotion?0:80}}
  AuroraToolTip {visible:control.hovered||control.visualFocus;text:control.label}
  contentItem:Image {cache:false;source:Qt.resolvedUrl("bar-icons/"+control.iconName+".svg");fillMode:Image.PreserveAspectFit;sourceSize:Qt.size(48,48)}
  background:Rectangle {
   radius:width/2
   color:control.accent?(control.down?Qt.darker(root.accentColor,1.15):control.hovered?Qt.lighter(root.accentColor,1.10):root.accentColor)
        :(control.down?Qt.alpha(root.theme.text,0.18):control.hovered?Qt.alpha(root.theme.text,0.12):Qt.alpha(root.theme.text,0.05))
   border.width:control.visualFocus?2:control.accent?0:1
   border.color:control.visualFocus?root.theme.focusRing:Qt.alpha(root.theme.text,0.10)
   Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion?0:120}}
  }
 }
 // Shuffle / repeat: state toggles, so they stay subtle until active rather than
 // competing with the play button for attention.
 component ToggleButton:Button {
  id:toggle
  required property string iconName
  required property string label
  property bool on:false
  readonly property int size:Math.round(36*UiPreferences.densityFactor)
  implicitWidth:size;implicitHeight:size
  padding:Math.round(9*UiPreferences.densityFactor)
  hoverEnabled:true;focusPolicy:Qt.StrongFocus
  Accessible.name:label+", "+(on?"on":"off")
  opacity:enabled?1:0.35
  AuroraToolTip {visible:toggle.hovered||toggle.visualFocus;text:toggle.Accessible.name}
  contentItem:AuroraIcon {iconName:toggle.iconName;colored:toggle.on}
  background:Rectangle {
   radius:width/2
   color:toggle.down?Qt.alpha(root.theme.text,0.14):toggle.hovered?Qt.alpha(root.theme.text,0.09):toggle.on?Qt.alpha(root.accentColor,0.14):"transparent"
   border.width:toggle.visualFocus?2:0
   border.color:root.theme.focusRing
   Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion?0:120}}
  }
 }
 ColumnLayout{anchors.fill:parent;spacing:14
 // Only meaningful with more than one player; MediaService tracks Spotify alone,
 // so this would otherwise be a permanent one-item dropdown.
 AuroraComboBox{visible:MediaService.players.length>1;Layout.fillWidth:true;model:MediaService.players.map(p=>({label:p.identity,id:p.dbusName}));textRole:"label";valueRole:"id";currentIndex:MediaService.players.findIndex(p=>p===root.player);enabled:MediaService.players.length>0;Accessible.name:"Media player";onActivated:MediaService.select(currentValue)}
 RowLayout{Layout.fillWidth:true;Layout.topMargin:4;spacing:16
  Rectangle{Layout.preferredWidth:132;Layout.preferredHeight:132;Layout.alignment:Qt.AlignTop;radius:root.theme.radiusCard;color:root.theme.crust;clip:true
   Image{id:albumArt;anchors.fill:parent;source:MediaService.art;asynchronous:true;cache:true;fillMode:Image.PreserveAspectCrop;mipmap:true;smooth:true}
   Text{anchors.centerIn:parent;visible:albumArt.status!==Image.Ready;text:"♫";color:root.accentColor;font.family:UiPreferences.fontFamily;font.pixelSize:UiPreferences.fontSize(44)}
  }
  ColumnLayout{id:trackMetadata;Layout.fillWidth:true;Layout.alignment:Qt.AlignVCenter;spacing:6
   Text{Layout.fillWidth:true;text:root.player?root.player.trackTitle||"Untitled track":"No active player";textFormat:Text.PlainText;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;maximumLineCount:3;elide:Text.ElideRight;color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:UiPreferences.fontSize(22);font.weight:Font.DemiBold}
   Text{Layout.fillWidth:true;text:root.player?root.player.trackArtist||root.player.identity:"Start music to see playback controls.";textFormat:Text.PlainText;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;maximumLineCount:2;elide:Text.ElideRight;color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody}
   Text{Layout.fillWidth:true;visible:text!=="";text:root.player?root.player.trackAlbum:"";textFormat:Text.PlainText;elide:Text.ElideRight;color:root.theme.subtext1;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
  }
 }
 ColumnLayout{Layout.fillWidth:true;spacing:2
  AuroraSlider {id:position;property double now:Date.now();Layout.fillWidth:true;accentColor:root.accentColor;from:0;to:100;stepSize:0.1;enabled:!!root.player&&root.player.canSeek&&MediaService.lengthKnown;value:{let tick=now;let p=root.player;return p&&MediaService.lengthKnown&&p.length>0?p.position/p.length*100:0;}onMoved:seekDelay.restart();onPressedChanged:if(!pressed&&enabled)seekDelay.restart();Accessible.name:"Track position"}
  RowLayout{Layout.fillWidth:true
   Text{text:{let tick=position.now;return root.player?MediaService.clock(root.player.position):"0:00";}color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
   Item{Layout.fillWidth:true}
   Text{text:root.player?(MediaService.lengthKnown?MediaService.clock(root.player.length):"Live / unknown length"):"—";color:root.theme.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
  }
 }
 Timer{id:seekDelay;interval:120;onTriggered:MediaService.seek(position.value)}
 RowLayout{Layout.fillWidth:true;Layout.topMargin:2;spacing:14
  Item{Layout.fillWidth:true}
  ToggleButton{objectName:"mediaShuffle";iconName:"shuffle";label:"Shuffle";on:!!root.player&&root.player.shuffle;enabled:!!root.player&&root.player.shuffleSupported;onClicked:root.player.shuffle=!root.player.shuffle}
  TransportButton{objectName:"mediaPrevious";iconName:"previous";label:"Previous track";enabled:!!root.player&&root.player.canGoPrevious;onClicked:root.player.previous()}
  TransportButton{objectName:"mediaPlayPause";iconName:root.player&&root.player.isPlaying?"pause":"play";label:root.player&&root.player.isPlaying?"Pause":"Play";accent:true;enabled:!!root.player&&root.player.canTogglePlaying;onClicked:root.player.togglePlaying()}
  TransportButton{objectName:"mediaNext";iconName:"next";label:"Next track";enabled:!!root.player&&root.player.canGoNext;onClicked:root.player.next()}
  ToggleButton{objectName:"mediaRepeat";iconName:root.player&&root.player.loopState===1?"repeat-one":"repeat";label:"Repeat";on:!!root.player&&root.player.loopState!==0;enabled:!!root.player&&root.player.loopSupported;onClicked:root.player.loopState=(root.player.loopState+1)%3}
  Item{Layout.fillWidth:true}
 }
 Rectangle{Layout.fillWidth:true;Layout.preferredHeight:1;color:root.theme.outline}
 Text{text:"Sound output";color:root.theme.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeBody;font.weight:Font.DemiBold}
 RowLayout{Layout.fillWidth:true;spacing:8
  AuroraComboBox{Layout.fillWidth:true;model:AudioService.outputs;textRole:"description";valueRole:"name";currentIndex:AudioService.outputs.findIndex(o=>o.is_default);enabled:AudioService.available&&!outputChange.running;Accessible.name:"Playback sound output";onActivated:{outputChange.command=["python3",Quickshell.env("HOME")+"/.config/hypr/scripts/aurora-media-output.py",currentValue,root.player?root.player.identity:"",root.player?root.player.desktopEntry:""];outputChange.running=true;}}
 }
 RowLayout{Layout.fillWidth:true;spacing:8
  Premium.PanelButton{label:"Sound settings";quiet:true;onClicked:root.open("volume")}
  Premium.PanelButton{label:"Audio effects";quiet:true;onClicked:root.open("musiceffects")}
  Item{Layout.fillWidth:true}
 }
 Text{visible:root.error!=="";Layout.fillWidth:true;text:root.error;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;color:root.theme.red;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:root.theme.typeDetail}
 Item{Layout.fillHeight:true}
 }
 Process{id:outputChange;onExited:(code,status)=>{root.error=code===0?"":"Could not change sound output";AudioService.refresh();}}
}
