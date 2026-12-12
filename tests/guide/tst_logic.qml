import QtQuick
import QtTest
import "../guide/GuideLogic.js" as Logic
import "../settings/SettingsEditorLogic.js" as Editor
import "../shell/PanelRegistry.js" as Registry
import "../Defaults.js" as Defaults
import "../RefRegistry.js" as Ref

// AT-01 .. AT-05, AT-13 (pure logic, run by qmltestrunner with no Quickshell types).
TestCase {
    name: "GuideLogic"

    readonly property var defaults: Defaults.DATA
    readonly property var list: defaults.keybindings.list
    readonly property string mainMod: defaults.keybindings.mainModifier

    function names(groups) { return groups.map(function (g) { return g.name }) }

    function test_AT01_groups_cover_defaults() {
        var groups = Logic.groupBindings(list, mainMod)
        var total = 0
        groups.forEach(function (g) { total += g.rows.length })
        compare(total, list.length, "every binding in exactly one group")
        var order = ["Apps & panels", "Windows", "Workspaces", "Mouse", "Session", "Media", "Other"]
        var seen = names(groups)
        var last = -1
        seen.forEach(function (n) {
            var idx = order.indexOf(n)
            verify(idx > last, "group order: " + n)
            last = idx
        })
        verify(seen.indexOf("Other") < 0, "no default binding is Other")
        for (var i = 0; i < list.length; i++)
            verify(order.indexOf(Logic.groupOf(list[i])) >= 0)
    }

    function test_AT01_rule_order() {
        compare(Logic.groupOf({ key: "mouse:272", action: "movewindow", flags: ["mouse"] }), "Mouse")
        compare(Logic.groupOf({ key: "XF86AudioMute", action: "workspace", flags: [] }), "Media")
        compare(Logic.groupOf({ key: "L", action: "exec", argument: "nova-lock now" }), "Session")
        compare(Logic.groupOf({ key: "L", action: "exec", argument: "nova-lockx" }), "Apps & panels")
        compare(Logic.groupOf({ key: "E", action: "exit" }), "Session")
        compare(Logic.groupOf({ key: "S", action: "movetoworkspace", argument: "1" }), "Workspaces")
        compare(Logic.groupOf({ key: "Q", action: "killactive" }), "Windows")
        compare(Logic.groupOf({ key: "Q", action: "somethingnew" }), "Other")
        compare(Logic.groupOf(null), "Other")
        compare(Logic.groupOf("x"), "Other")
        compare(Logic.groupOf({}), "Other")
    }

    function test_AT01_garbage() {
        compare(Logic.groupBindings(null).length, 0)
        compare(Logic.groupBindings("x").length, 0)
        compare(Logic.groupBindings([null, 3, {}]).length, 1)
    }

    function test_AT02_first_keys_defaults() {
        var fk = Logic.firstKeys(list, mainMod)
        compare(fk.map(function (r) { return r.label }), ["Open a terminal", "Search and launch",
            "Close the window", "Lock the screen", "Settings", "Screenshot"])
        compare(fk[0].keys, Editor.keysText(list[0], mainMod))
        compare(fk[0].keys, "Super + Return")
        compare(fk[1].keys, "Super + Space")
        compare(fk[2].keys, "Super + Q")
        compare(fk[3].keys, "Super + L")
        compare(fk[4].keys, "Super + comma")
        compare(fk[5].keys, "Print")
    }

    function test_AT02_first_keys_missing_and_garbage() {
        var noLock = list.filter(function (b) { return b.argument !== "nova-lock" })
        var fk = Logic.firstKeys(noLock, mainMod)
        compare(fk.length, 5)
        verify(fk.every(function (r) { return r.label !== "Lock the screen" }))
        compare(Logic.firstKeys(null), [])
        compare(Logic.firstKeys("x"), [])
        compare(Logic.firstKeys(42, 7), [])
        compare(Logic.firstKeys([null, 1, "a", {}]), [])
    }

    function test_AT02_first_keys_alternatives() {
        var l = [
            { modifiers: ["ALT"], key: "T", action: "exec", argument: "foot --server", flags: [] },
            { modifiers: ["MAIN"], key: "D", action: "exec", argument: "nova panel open applauncher", flags: [] },
            { modifiers: ["MAIN"], key: "I", action: "exec", argument: "nova panel open settings", flags: [] },
            { modifiers: ["MAIN"], key: "X", action: "exec", argument: "nova panel toggle settings extra", flags: [] }
        ]
        var fk = Logic.firstKeys(l, "CTRL")
        compare(fk.length, 3)
        compare(fk[0].keys, "Alt + T")
        compare(fk[1].keys, "Ctrl + D")
        compare(fk[2].keys, "Ctrl + I")
        // first match wins
        var two = [l[1], { modifiers: [], key: "Z", action: "exec", argument: "nova panel toggle applauncher" }]
        compare(Logic.firstKeys(two, "SUPER")[0].keys, "Super + D")
    }

    function test_AT03_filter_rows() {
        var rows = [{ keys: "Super + Return", description: "exec kitty" },
                    { keys: "Super + Q", description: "killactive" }]
        compare(Logic.filterRows(rows, "").length, 2)
        compare(Logic.filterRows(rows, "   ").length, 2)
        compare(Logic.filterRows(rows, "RETURN").length, 1)
        compare(Logic.filterRows(rows, "KiLL")[0].keys, "Super + Q")
        compare(Logic.filterRows(rows, "super").length, 2)
        compare(Logic.filterRows(rows, "zzz").length, 0)
        compare(Logic.filterRows(null, "a").length, 0)
        compare(Logic.filterRows(rows, null).length, 2)
        compare(Logic.filterRows([null, 3, rows[0]], "kitty").length, 1)
    }

    function test_AT04_update_message() {
        compare(Logic.updateMessage({ enabled: false, installed: "1.0.0", error: null }),
                "Update checks are off. Choose an update source in Settings → General.")
        compare(Logic.updateMessage({ enabled: true, installed: "3.4.0", latest: "3.5.0", update: true, error: null }),
                "Nova 3.5.0 is available (you have 3.4.0).")
        compare(Logic.updateMessage({ enabled: true, latest: "3.5.0", update: true }),
                "Nova 3.5.0 is available (you have unknown).")
        compare(Logic.updateMessage({ enabled: true, installed: "3.4.0", latest: "3.4.0", update: false }),
                "You have the latest version (3.4.0).")
        compare(Logic.updateMessage({ enabled: true, update: true, latest: "", installed: "3.4.0" }),
                "You have the latest version (3.4.0).")
        compare(Logic.updateMessage({ enabled: true, installed: "3.4.0", error: "URLError: boom" }),
                "Could not check for updates. URLError: boom")
        compare(Logic.updateMessage({ enabled: false, error: "bad" }), "Could not check for updates. bad")
        compare(Logic.updateMessage({ error: "a\nb\r\nc" }), "Could not check for updates. a b c")
        var long = ""
        for (var i = 0; i < 300; i++) long += "x"
        var m = Logic.updateMessage({ error: long })
        var tail = m.substring("Could not check for updates. ".length)
        compare(tail.length, 200)
        compare(tail.charAt(199), "…")
        var exact = long.substring(0, 200)
        compare(Logic.updateMessage({ error: exact }).substring("Could not check for updates. ".length), exact)
        var bad = "Could not check for updates."
        compare(Logic.updateMessage(null), bad)
        compare(Logic.updateMessage(undefined), bad)
        compare(Logic.updateMessage("text"), bad)
        compare(Logic.updateMessage(7), bad)
        compare(Logic.updateMessage([]), bad)
    }

    function test_AT05_normalise_page() {
        compare(Logic.normalisePage("welcome"), "welcome")
        compare(Logic.normalisePage("keys"), "keys")
        compare(Logic.normalisePage("updates"), "updates")
        compare(Logic.normalisePage("bogus"), "welcome")
        compare(Logic.normalisePage(""), "welcome")
        compare(Logic.normalisePage(null), "welcome")
        compare(Logic.normalisePage(undefined), "welcome")
        compare(Logic.normalisePage(3), "welcome")
        compare(Logic.normalisePage("KEYS"), "welcome")
    }

    function test_AT13_registry() {
        var r = Registry.lookup("guide")
        compare(r.status, "ok")
        compare(r.entry.file, "guide/GuidePanel.qml")
        compare(r.entry.placement, "centre")
        compare(r.entry.width, 720)
        compare(r.entry.height, 600)
        compare(r.entry.argumentProperty, "page")
        compare(Registry.RESERVED.length, 0)
        compare(Registry.lookup("settings").entry.file, "settings/SettingsHome.qml")
    }

    function test_AT13_other_rows_unchanged() {
        var ref = Ref.rows()
        if (ref === null) skip("inbox copy of PanelRegistry.js not present")
        var cur = JSON.stringify(Registry.PANELS)
        var old = JSON.parse(ref)
        var now = JSON.parse(cur)
        compare(now.length, old.length + 1)
        compare(JSON.stringify(now.slice(0, old.length)), JSON.stringify(old))
        compare(now[now.length - 1].names, ["guide"])
        compare(Registry.NAME_PATTERN.source, Defaults.REGISTRY_PATTERN)
    }
}
