import QtQuick
import "../" as Shell
Rectangle {
 id:root
 property string avatar:""
 property real size:64
 width:size;height:size;radius:size*0.28;color:Shell.NovaColors.onyx?Shell.NovaColors.surfaceRaised:"#24364f";clip:true
 property string chosen:avatar.startsWith("builtin:")?avatar.slice(8):"builder"
 Image {
  id:portrait;anchors.fill:parent;asynchronous:true
  source:root.avatar&&!root.avatar.startsWith("builtin:")?"file://"+root.avatar:Qt.resolvedUrl("assets/"+root.chosen+".svg")
  fillMode:Image.PreserveAspectCrop
 }
 Image {anchors.fill:parent;visible:portrait.status===Image.Error;source:"assets/builder.svg";fillMode:Image.PreserveAspectFit}
}
