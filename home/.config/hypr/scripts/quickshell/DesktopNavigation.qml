pragma Singleton
import QtQuick
QtObject {
    property string activeWidget: "hidden"
    property var history: []
    readonly property bool canGoBack: history.length > 0
    signal commandRequested(string command, string widget, string argument)
    function navigate(command, widget, argument) { commandRequested(command, widget || "", argument || ""); }
}
