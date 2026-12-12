import QtQuick
// Test-only stand-in: never runs anything.
QtObject {
    property var command: []
    property bool running: false
    property var stdout: null
    signal exited(int exitCode, int exitStatus)
}
