pragma Singleton
import QtQuick
QtObject {
    property bool highContrast: false
    property real lineHeight: 1
    property bool reducedMotion: true
    property real densityFactor: 1.0
    property string fontFamily: "sans-serif"
    property real letterSpacing: 0
    property real wordSpacing: 0
    function fontSize(n) { return n }
}
