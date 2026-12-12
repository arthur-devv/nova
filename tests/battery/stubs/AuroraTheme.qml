pragma Singleton
import QtQuick
QtObject {
    property var contrast: ({ base: "#000000", subtext0: "#ffffff", subtext1: "#ffffff", outline: "#ffffff" })
    function onAccent(c) { return "#000000" }
}
