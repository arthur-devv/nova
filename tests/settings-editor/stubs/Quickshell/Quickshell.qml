pragma Singleton
import QtQuick
// Test-only stand-in for the Quickshell core singleton.
QtObject {
    function env(name) { return name === "HOME" ? "/tmp/test-home" : "" }
    function execDetached(cmd) {}
}
