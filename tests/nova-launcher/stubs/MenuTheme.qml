import QtQuick
// Test stand-in for the shell's MenuTheme (only what Panel.qml reads).
QtObject {
    readonly property color panel: "#1b1e25"
    readonly property color text: "#e6e8ef"
    readonly property color subtext0: "#aab0c0"
    readonly property color panelOutline: "#353a45"
    readonly property color cardOutline: "#2c3039"
    readonly property color iconWell: "#2c3039"
    readonly property color surface1: "#353a45"
    readonly property color blue: "#9db2e0"
    readonly property color focusRing: "#9db2e0"
    readonly property int panelRadius: 20
    readonly property int radiusControl: 10
    readonly property int typeTitle: 22
    readonly property int detailTextSize: 13
    readonly property int motionFast: 0
    function controlSurface(down, hovered, a, b) { return "transparent"; }
}
