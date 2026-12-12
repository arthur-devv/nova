import QtQuick
import "../" as Shell
Text {
 property bool muted:false
 property bool heading:false
 Shell.MenuTheme {id:theme}
 textFormat:Text.PlainText;color:muted?theme.subtext0:theme.text
 font.family:Shell.UiPreferences.fontFamily;font.pixelSize:heading?theme.typeTitle:theme.typeBody
 font.weight:heading?Font.DemiBold:Font.Normal
 font.letterSpacing:Shell.UiPreferences.letterSpacing;font.wordSpacing:Shell.UiPreferences.wordSpacing
 wrapMode:Text.WordWrap;lineHeight:Shell.UiPreferences.lineHeight
}
