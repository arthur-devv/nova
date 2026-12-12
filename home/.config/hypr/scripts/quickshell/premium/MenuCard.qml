import QtQuick
import "../"
Rectangle {
 id:root
 MenuTheme {id:palette}
 property color accent:palette.blue
 property bool tinted:false
 property int padding:16
 default property alias content:body.data
 implicitHeight:body.childrenRect.height+padding*2
 radius:palette.radiusCard
 color:tinted&&UiPreferences.colorfulControls?Qt.tint(palette.cardHighlight,Qt.alpha(accent,.035)):palette.cardHighlight
 border.width:UiPreferences.highContrast?1:0;border.color:palette.cardOutline
 Item {id:body;x:root.padding;y:root.padding;width:Math.max(0,parent.width-root.padding*2);height:Math.max(0,parent.height-root.padding*2)}
}
