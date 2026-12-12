pragma Singleton
import QtQuick
QtObject {
    property bool showCalendar: true; property bool showMedia: true; property bool showTray: true
    property bool showDate: true; property bool reducedMotion: true; property bool highContrast: false
    property string fontFamily: "Sans"; property real letterSpacing: 0; property real wordSpacing: 0
    function fontSize(b) { return b }
}
