import QtQuick
import "../"
Rectangle {
    id: root
    MenuTheme {id:palette}
    property string text: ""
    property bool error: false
    property color tint: error ? palette.red : palette.blue
    visible: text.length>0
    implicitHeight: Math.max(48,copy.implicitHeight+24)
    radius: palette.radiusControl
    color: root.error ? Qt.tint(palette.surface0,Qt.alpha(tint,0.08)) : palette.surface0;border.width:UiPreferences.highContrast||root.error?1:0;border.color:UiPreferences.highContrast?palette.outline:Qt.alpha(tint,0.2)
    Rectangle {x:12;y:12;width:24;height:24;radius:12;color:Qt.alpha(root.tint,0.12);Text {anchors.centerIn:parent;text:root.error?"!":"i";font.family:UiPreferences.fontFamily;font.pixelSize:palette.typeBody;font.weight:Font.DemiBold;color:root.tint}}
    Text {id:copy;x:46;y:12;width:Math.max(0,parent.width-58);text:root.text;textFormat:Text.PlainText;wrapMode:Text.WordWrap;lineHeight:UiPreferences.lineHeight;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing;font.family:UiPreferences.fontFamily;font.pixelSize:palette.typeBody;color:palette.text}
}
