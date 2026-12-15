pragma Singleton
import QtQuick
QtObject {
    property bool highContrast: false
    property real densityFactor: 1.0
    property string fontFamily: "sans"
    property real letterSpacing: 0
    property real wordSpacing: 0
    property real lineHeight: 1
    property bool reducedMotion: true
    function fontSize(n) { return n }
}
