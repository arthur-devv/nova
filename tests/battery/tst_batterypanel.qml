import QtQuick
import QtTest
import "battery"

// Q-level tests AT-08..AT-12. Run through run_tests.sh, which builds a fixture
// shell root and imports its battery/ folder (see FIXTURE import path).
Item {
    id: top
    width: 440; height: 520

    Component { id: stubComp
        QtObject {
            property var power: null
            property var profile: null
            property var calls: []
            function setProfile(name) { calls = calls.concat([name]); return true }
        }
    }
    Component { id: panelComp; BatteryPanel { width: 400; height: 480 } }

    function bat(p, st, mins, id) { return { id: id || "dev-secret", percent: p, state: st, minutesRemaining: mins } }
    function prof(active) { return { available: true, active: active, choices: ["power-saver", "balanced", "performance"] } }

    TestCase {
        id: tc
        name: "BatteryPanel"
        when: windowShown
        property var stub: null
        property var panel: null

        function make(power, profile) {
            stub = createTemporaryObject(stubComp, top)
            stub.power = power
            stub.profile = profile
            panel = createTemporaryObject(panelComp, top, { status: stub })
            verify(panel)
        }
        function text(name) { var o = findChild(panel, name); verify(o, name); return o.text }
        function shown(name) { var o = findChild(panel, name); return o && o.visible }
        function rowsOf() { return findChild(panel, "batteryList") }

        function test_AT08_single() {
            make({ available: true, onAc: false, batteries: [bat(42, "discharging", 130)] }, prof("balanced"))
            compare(text("percentText"), "42%")
            compare(text("statusText"), "On battery · 2 h 10 min left")
            compare(text("sourceValue"), "Battery")
            verify(!rowsOf().visible)
            compare(panel.title, "Power")
        }
        function test_AT09_two() {
            make({ available: true, onAc: true, combinedPercent: 60, batteries: [bat(80, "charging", 20, "BAT0"), bat(40, "discharging", null, "BAT1")] }, prof("balanced"))
            verify(rowsOf().visible)
            compare(text("percentText"), "60%")
            var labels = []
            for (var i = 0; i < rowsOf().children.length; i++) collect(rowsOf(), labels)
            compare(labels.join(","), "Battery 1,Battery 2")
            compare(text("sourceValue"), "AC adapter")
        }
        function collect(item, out) {
            // gather rowLabel texts below item (once)
            if (out.length) return
            var stack = [item]
            while (stack.length) {
                var it = stack.shift()
                if (it.objectName === "rowLabel") out.push(it.text)
                for (var j = 0; j < it.children.length; j++) stack.push(it.children[j])
            }
            out.sort()
        }
        function test_AT10_empty() {
            make({ available: true, onAc: true, batteries: [] }, prof("balanced"))
            compare(text("emptyText"), "No battery — running on mains power")
            verify(!shown("summaryCard"))
            make({ available: true, onAc: false, batteries: [] }, prof("balanced"))
            compare(text("emptyText"), "No battery detected")
            make({ available: true, onAc: null, batteries: [] }, prof("balanced"))
            compare(text("emptyText"), "No battery detected")
            make({ available: false, onAc: true, batteries: [bat(50, "full")] }, prof("balanced"))
            compare(text("emptyText"), "No battery — running on mains power")
            compare(text("sourceValue"), "AC adapter")
            make(null, prof("balanced"))
            compare(text("emptyText"), "Power information is not available. Is nova-status running?")
            verify(!shown("profileSection"))
            verify(!shown("sourceValue"))
        }
        function test_AT10b_no_profile() {
            make({ available: true, onAc: true, batteries: [] }, null)
            compare(text("profileHint"), "Power profiles are not available on this system")
            verify(!shown("profile-balanced"))
        }
        function click(name) { var b = findChild(panel, name); verify(b, name); mouseClick(b) }

        function test_AT11_profile() {
            make({ available: true, onAc: true, batteries: [bat(50, "full")] }, prof("balanced"))
            panel.switchTimeoutMs = 100
            click("profile-balanced")
            compare(stub.calls.length, 0)                      // active: nothing
            click("profile-performance")
            compare(stub.calls.length, 1)
            compare(stub.calls[0], "performance")
            compare(text("profileHint"), "Switching…")
            click("profile-power-saver")                        // ignored while switching
            click("profile-performance")
            compare(stub.calls.length, 1)
            stub.profile = prof("performance")
            compare(panel.pendingProfile, "")
            verify(text("profileHint") !== "Switching…")
            wait(200)                                           // old timer must not flag an error
            verify(text("profileHint") !== "Could not change the power profile")
            // timeout path
            click("profile-power-saver")
            compare(stub.calls.length, 2)
            compare(text("profileHint"), "Switching…")
            tryCompare(panel, "switchFailed", true, 1000)
            compare(text("profileHint"), "Could not change the power profile")
            click("profile-power-saver")                        // next click retries
            compare(stub.calls.length, 3)
            compare(text("profileHint"), "Switching…")
        }
        function test_AT11b_only_present_choices() {
            make({ available: true, onAc: true, batteries: [bat(50, "full")] }, { available: true, active: "balanced", choices: ["balanced", "performance"] })
            verify(!findChild(panel, "profile-power-saver"))
            verify(findChild(panel, "profile-balanced"))
        }
        function test_AT12_live() {
            make({ available: true, onAc: false, batteries: [bat(42, "discharging", 130)] }, prof("balanced"))
            compare(text("percentText"), "42%")
            stub.power = { available: true, onAc: false, batteries: [bat(17, "discharging", 20)] }
            compare(text("percentText"), "17%")
            compare(text("statusText"), "On battery · 20 min left")
            stub.power = null
            compare(text("emptyText"), "Power information is not available. Is nova-status running?")
        }
    }
}
