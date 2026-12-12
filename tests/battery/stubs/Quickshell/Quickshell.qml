pragma Singleton
import QtQuick
// Test stand-in for the Quickshell module: nothing is run or spawned.
QtObject {
    function env(name) { return "" }
    function execDetached(cmd) {}
}
