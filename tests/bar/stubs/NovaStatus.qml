pragma Singleton
import QtQuick
QtObject {
    property var power: null; property var network: null; property var bluetooth: null
    property var keyboard: null; property var audio: null
    function setMute(t, v) { return false }
}
