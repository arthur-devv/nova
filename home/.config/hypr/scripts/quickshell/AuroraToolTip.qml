import QtQuick
import QtQuick.Controls
ToolTip {
 id:root
 MenuTheme {id:theme}
 delay:650
 timeout:0
 padding:12
 implicitWidth:Math.min(404,caption.implicitWidth+leftPadding+rightPadding)
 font.family:UiPreferences.fontFamily
 font.pixelSize:theme.typeDetail
 contentItem:Text {id:caption;text:root.text;textFormat:Text.PlainText;font.family:root.font.family;font.pixelSize:root.font.pixelSize;color:theme.text;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing}
 background:Rectangle {radius:theme.radiusControl;color:theme.surface0;border.width:1;border.color:theme.panelOutline}
}
