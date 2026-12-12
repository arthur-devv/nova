import QtQuick
// Test-only stand-in: every file reads as missing, so singletons use defaults.
QtObject {
    property string path: ""
    property bool watchChanges: false
    property bool blockLoading: false
    property bool printErrors: false
    signal loaded()
    signal loadFailed(var error)
    signal fileChanged()
    function text() { return ""; }
    function reload() { }
    Component.onCompleted: loadFailed(0)
}
