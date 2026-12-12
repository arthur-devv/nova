import QtQuick
// Stand-in: every file reads as unreadable, so Nova falls back to built-in theme values.
QtObject {
    property string path
    property bool watchChanges
    property bool blockLoading
    property bool printErrors
    signal loaded()
    signal loadFailed(var error)
    signal fileChanged()
    function text() { return "" }
    function reload() {}
    Component.onCompleted: loadFailed(0)
}
