import QtQuick
import QtQuick.Controls
Menu {
 id:root
 objectName:"auroraContextMenu"
 MenuTheme {id:theme}
 implicitWidth:Math.max(280,contentItem.implicitWidth+leftPadding+rightPadding)
 padding:theme.spaceSmall
 modal:false
 enter:Transition {NumberAnimation {property:"opacity";from:0;to:1;duration:theme.motionFast;easing.type:Easing.OutCubic}}
 exit:Transition {NumberAnimation {property:"opacity";from:1;to:0;duration:theme.motionExit;easing.type:Easing.InQuad}}
 closePolicy:Popup.CloseOnEscape|Popup.CloseOnPressOutside
 background: Rectangle {
     radius: theme.radiusCard
     color: theme.panelHighlight
     border.width: 1
     border.color: theme.panelOutline
 }
 delegate:AuroraMenuItem {}
}
