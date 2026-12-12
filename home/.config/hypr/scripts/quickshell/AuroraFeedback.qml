pragma Singleton
import QtQuick
QtObject {
    id:root
    property string message:""
    function dismiss(){message="";timer.stop();}
    function show(text) {message=text;timer.restart();}
    property var timer:Timer {interval:UiPreferences.extraReadingTime?12000:4000;onTriggered:root.message=""}
}
