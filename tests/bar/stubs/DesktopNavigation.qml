pragma Singleton
import QtQuick
QtObject {
    property string activeWidget: "hidden"
    function navigate(command, widget, argument) {}
}
