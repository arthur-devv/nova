pragma Singleton
import QtQuick
// Test-only stand-in for the Quickshell core singleton (the real plugin only loads inside `quickshell`).
QtObject {
    function env(name) { return ""; }
    function execDetached(spec) { }
    function iconPath(name, check) { return ""; }
}
