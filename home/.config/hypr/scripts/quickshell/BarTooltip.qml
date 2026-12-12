import QtQuick
import Quickshell

PopupWindow {
    id: hint
    required property Item targetItem
    property bool hovering: false
    property string text: ""
    property bool ready: false
    onHoveringChanged: {
        ready = false;
        if (hovering) delay.restart(); else delay.stop();
    }
    Timer { id: delay; interval: 550; onTriggered: hint.ready = hint.hovering }
    visible: ready && hovering && targetItem.visible && text.length > 0
    anchor.item: targetItem
    anchor.rect.x: Math.round(targetItem.width / 2)
    anchor.rect.y: -12
    anchor.rect.width: 1
    anchor.rect.height: 1
    anchor.edges: Edges.Top
    anchor.gravity: Edges.Top
    grabFocus: false
    mask: Region {}
    color: "transparent"
    implicitWidth: Math.min(360, Math.max(64, Math.ceil(measure.implicitWidth) + 36))
    implicitHeight: caption.implicitHeight + 16
    MenuTheme { id: theme }
    Text { id: measure; visible: false; text: hint.text; textFormat: Text.PlainText; font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing; font.pixelSize:UiPreferences.fontSize(13) }
    Rectangle {
        anchors.fill: parent
        radius: theme.radiusControl
        color: theme.surface0
        border.width: 1
        border.color: theme.outline
        Text {
            id: caption
            x: 14; y: 8; width: hint.width - 28; horizontalAlignment: Text.AlignHCenter
            text: hint.text
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            maximumLineCount: 8
            elide: Text.ElideRight
            font.family:UiPreferences.fontFamily;font.letterSpacing:UiPreferences.letterSpacing;font.wordSpacing:UiPreferences.wordSpacing
            font.pixelSize:UiPreferences.fontSize(13)
            color: theme.text
        }
    }
}
