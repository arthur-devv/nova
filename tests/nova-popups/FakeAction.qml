import QtQuick
QtObject {
    property string identifier
    property string text
    property int invoked: 0
    function invoke() { invoked++ }
}
