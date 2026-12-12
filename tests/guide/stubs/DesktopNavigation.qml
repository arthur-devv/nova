pragma Singleton
import QtQuick
QtObject {
    property string activeWidget: "hidden"
    property var history: []
    property bool canGoBack: false
    property var log: []
    signal commandRequested(string command, string widget, string argument)
    function navigate(command, widget, argument) {
        log = log.concat([[command, widget === undefined ? "" : widget, argument === undefined ? "" : argument]])
    }
}
