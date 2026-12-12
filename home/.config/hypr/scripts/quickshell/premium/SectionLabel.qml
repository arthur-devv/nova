import QtQuick
import "../"
Text {
    MenuTheme { id: palette }
    color: palette.subtext0
    font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing
    font.pixelSize: palette.typeDetail
    font.weight: Font.DemiBold
    textFormat: Text.PlainText
    elide: Text.ElideRight
}
