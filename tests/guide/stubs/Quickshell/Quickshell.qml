pragma Singleton
import QtQuick
// Test stub: the real module needs the Quickshell host.
QtObject {
    function env(name) { return name === "HOME" ? "/nonexistent-home" : "" }
}
