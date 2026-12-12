pragma Singleton
import QtQuick
QtObject {
    property bool canGoBack: false
    property string activeWidget: "hidden"
    property var lastCall: null
    function navigate(command, widget, argument) { lastCall = [command, widget, argument] }
}
