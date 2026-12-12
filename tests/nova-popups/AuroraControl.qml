pragma Singleton
import QtQuick
import Quickshell

// Test stand-in for the existing AuroraControl singleton (not delivered).
Singleton {
    property bool notificationsMuted: false
    property var disabledApps: []
    function appEnabled(appName) { return disabledApps.indexOf(appName) < 0 }
}
