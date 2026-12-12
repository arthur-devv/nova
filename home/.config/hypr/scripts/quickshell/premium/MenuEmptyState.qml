import QtQuick
import QtQuick.Layouts
import "../"
Item {
 id:root
 MenuTheme {id:palette}
 property string iconName:"overview"
 property string title:"Nothing here yet"
 property string detail:""
 implicitHeight:content.implicitHeight+40
 ColumnLayout {id:content;anchors.centerIn:parent;width:Math.max(0,Math.min(480,parent.width-40));spacing:10
 Rectangle {Layout.alignment:Qt.AlignHCenter;width:48;height:48;radius:16;color:palette.iconWell
 AuroraIcon {anchors.centerIn:parent;iconName:root.iconName;colored:false;width:24;height:24}}
 Text {Layout.fillWidth:true;text:root.title;textFormat:Text.PlainText;wrapMode:Text.WordWrap;horizontalAlignment:Text.AlignHCenter;color:palette.text;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:palette.typeBody;font.weight:Font.DemiBold;lineHeight:UiPreferences.lineHeight}
 Text {visible:root.detail!=="";Layout.fillWidth:true;text:root.detail;textFormat:Text.PlainText;wrapMode:Text.WordWrap;horizontalAlignment:Text.AlignHCenter;color:palette.subtext0;font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.pixelSize:palette.typeDetail;lineHeight:UiPreferences.lineHeight}
 }
}
