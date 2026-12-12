import QtQuick
import QtTest
import "../../home/.config/hypr/scripts/quickshell/MonitorIdentity.js" as Identity

TestCase {
    name: "MonitorIdentity"

    function screen(name, serial) { return { name: name, serialNumber: serial || "" } }

    function test_preferred_serial_wins() {
        const screens = [screen("DP-1", "AAA"), screen("HDMI-A-1", "BBB")]
        compare(Identity.mainScreen(screens, [], ["BBB", "AAA"]).name, "HDMI-A-1")
    }

    function test_live_monitor_serial() {
        const screens = [screen("DP-1"), screen("DP-2")]
        const monitors = [{ name: "DP-2", lastIpcObject: { serial: "CCC" } }]
        compare(Identity.mainScreen(screens, monitors, ["CCC"]).name, "DP-2")
    }

    function test_fallback_is_stable_by_connector_name() {
        compare(Identity.mainScreen([screen("HDMI-A-1"), screen("DP-3")], [], []).name, "DP-3")
        compare(Identity.mainScreen([screen("DP-3"), screen("HDMI-A-1")], [], ["missing"]).name, "DP-3")
    }

    function test_no_screens() {
        compare(Identity.mainScreen([], [], ["AAA"]), null)
        compare(Identity.mainScreen(null, null, null), null)
    }
}
