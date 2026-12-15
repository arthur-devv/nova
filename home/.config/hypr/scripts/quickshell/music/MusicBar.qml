import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../"
Rectangle {
 id:root;objectName:"novaMusicBar"
 property var player:MediaService.player
 property string artwork:MediaService.art
 property real availableWidth:300
 property bool selected:false
 signal openRequested()
 readonly property bool compact:width<280
 readonly property bool playing:!!player&&player.isPlaying
 readonly property bool knownLength:!!player&&player.lengthSupported&&Number.isFinite(player.length)&&player.length>0&&player.length<2147483647
 property double positionTick:0
 width:Math.max(0,Math.min(300,availableWidth));height:Math.round(42*UiPreferences.densityFactor)
 radius:10;color:UiPreferences.highContrast?theme.surface0:Qt.alpha(theme.surface0,0.65)
 border.width:1;border.color:selected?Qt.alpha(theme.blue,0.45):Qt.alpha(theme.text,0.08)
 MenuTheme {id:defaultTones}
 property var barTheme: null
 readonly property var theme: barTheme || defaultTones
 Timer {interval:1000;repeat:true;running:root.visible&&root.playing;onTriggered:root.positionTick=Date.now()}
 RowLayout {anchors.fill:parent;anchors.leftMargin:4;anchors.rightMargin:4;anchors.bottomMargin:0;spacing:2
  Button {
   id:details;objectName:"musicBarDetails";Layout.fillWidth:true;Layout.minimumWidth:0;Layout.fillHeight:true;padding:0;hoverEnabled:true;focusPolicy:Qt.StrongFocus
   Accessible.name:root.player?"Open music player: "+root.player.trackTitle+", "+root.player.trackArtist:"Open music player"
   onClicked:root.openRequested()
   background:Rectangle {radius:theme.radiusControl;color:details.hovered?Qt.alpha(theme.text,0.06):"transparent";border.width:details.visualFocus?2:0;border.color:theme.focusRing}
   contentItem:RowLayout {spacing:6
    Rectangle {Layout.preferredWidth:Math.round(40*UiPreferences.densityFactor);Layout.preferredHeight:Math.round(40*UiPreferences.densityFactor);radius:6;color:theme.mantle;clip:true
     Image {id:cover;anchors.fill:parent;source:root.artwork;asynchronous:true;cache:true;fillMode:Image.PreserveAspectCrop;mipmap:true;smooth:true}
     Text {anchors.centerIn:parent;visible:cover.status!==Image.Ready;text:"♫";color:theme.blue;font.pixelSize:UiPreferences.fontSize(19)}
    }
    ColumnLayout {Layout.fillWidth:true;Layout.minimumWidth:0;spacing:0
     Text {objectName:"musicBarTitle";Layout.fillWidth:true;Layout.minimumWidth:0;text:root.player?(root.player.trackTitle||"Spotify"):"No music playing";textFormat:Text.PlainText;elide:Text.ElideRight;color:theme.text;font.family:UiPreferences.fontFamily;font.pixelSize:Math.round(12*UiPreferences.densityFactor);font.weight:Font.DemiBold}
     Text {Layout.fillWidth:true;Layout.minimumWidth:0;text:root.player?(root.player.trackArtist||root.player.identity):"Open player";textFormat:Text.PlainText;elide:Text.ElideRight;color:theme.subtext0;font.family:UiPreferences.fontFamily;font.pixelSize:Math.round(10*UiPreferences.densityFactor)}
    }
   }
  }
  ControlButton {objectName:"musicBarPrevious";visible:!root.compact;iconName:"previous";label:"Previous track";enabled:!!root.player&&root.player.canGoPrevious;onClicked:root.player.previous()}
  ControlButton {objectName:"musicBarPlayPause";iconName:root.playing?"pause":"play";label:root.playing?"Pause music":"Play music";enabled:!!root.player&&root.player.canTogglePlaying;onClicked:root.player.togglePlaying();accent:true}
  ControlButton {objectName:"musicBarNext";visible:!root.compact;iconName:"next";label:"Next track";enabled:!!root.player&&root.player.canGoNext;onClicked:root.player.next()}
 }
 Rectangle {visible:root.knownLength;x:Math.round(40*UiPreferences.densityFactor)+10;y:parent.height-3;width:parent.width-x-10;height:2;radius:1;color:theme.surface1
  Rectangle {height:parent.height;radius:1;color:Qt.alpha(theme.blue,0.75);width:{let tick=root.positionTick;return parent.width*(root.knownLength?Math.max(0,Math.min(1,root.player.position/root.player.length)):0);}}
 }
 component ControlButton:Button {
  id:control
  required property string iconName
  required property string label
  property bool accent:false
  Layout.preferredWidth:Math.round((accent?32:28)*UiPreferences.densityFactor);Layout.preferredHeight:Layout.preferredWidth
  padding:Math.round((accent?8:6)*UiPreferences.densityFactor);hoverEnabled:true;focusPolicy:Qt.StrongFocus;Accessible.name:label
  opacity:enabled?1:0.35
  scale:down?0.94:1
  Behavior on scale {NumberAnimation {duration:UiPreferences.reducedMotion?0:80}}
  contentItem:Image {cache:false;source:Qt.resolvedUrl("bar-icons/"+control.iconName+".svg");fillMode:Image.PreserveAspectFit;sourceSize:Qt.size(32,32)}
  background:Rectangle {
   radius:width/2
   color:control.down?Qt.alpha(theme.text,0.18):control.hovered?Qt.alpha(theme.text,0.12):Qt.alpha(theme.text,0.045)
   border.width:control.visualFocus?2:1
   border.color:control.visualFocus?theme.text:Qt.alpha(theme.text,0.08)
   Behavior on color {ColorAnimation {duration:UiPreferences.reducedMotion?0:100}}
  }
 }
}
