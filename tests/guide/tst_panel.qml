import QtQuick
import QtTest
import "../"
import "../guide"

// AT-08 .. AT-12: the panel against stub Quickshell types and fake back ends.
Item {
    id: host
    width: 760
    height: 640

    readonly property string settingsPath: "/fake/nova-settings-edit"
    readonly property string updatePath: "/fake/nova-update-check.py"

    function doc(bindings, showGuide) {
        return { version: 2, general: { workspaceCount: 5, showGuideAtStartup: showGuide, showHelpButton: true },
                 interface: { scale: 1.0 },
                 keybindings: { mainModifier: "SUPER", list: bindings } }
    }
    readonly property var threeBindings: [
        { modifiers: ["MAIN"], key: "Return", action: "exec", argument: "kitty", flags: [] },
        { modifiers: ["MAIN"], key: "Q", action: "killactive", argument: "", flags: [] },
        { modifiers: ["MAIN"], key: "1", action: "workspace", argument: "1", flags: [] }
    ]
    readonly property var richBindings: [
        { modifiers: ["MAIN"], key: "Return", action: "exec", argument: "kitty", flags: [] },
        { modifiers: ["MAIN"], key: "Space", action: "exec", argument: "nova panel toggle applauncher", flags: [] },
        { modifiers: ["MAIN"], key: "Q", action: "killactive", argument: "", flags: [] },
        { modifiers: ["MAIN"], key: "L", action: "exec", argument: "nova-lock", flags: [] },
        { modifiers: ["MAIN"], key: "comma", action: "exec", argument: "nova panel toggle settings", flags: [] },
        { modifiers: [], key: "Print", action: "exec", argument: "nova-screenshot", flags: [] }
    ]

    // Fake settings back end: serves `loadDoc` and records saves.
    property var loadDoc: doc(threeBindings, true)
    property bool loadFails: false
    property bool saveFails: false
    property var updateOutput: ""
    property int updateCode: 0

    function backend(cmd, stdin) {
        if (cmd[0] === settingsPath && cmd[1] === "load")
            return loadFails ? { code: 1, out: "" } : { code: 0, out: JSON.stringify({ settings: loadDoc }) }
        if (cmd[0] === settingsPath && cmd[1] === "save")
            return saveFails ? { code: 1, out: JSON.stringify({ ok: false }) }
                             : { code: 0, out: JSON.stringify({ ok: true, settings: JSON.parse(stdin) }) }
        if (cmd[0] === "python3" && cmd[1] === updatePath)
            return { code: updateCode, out: updateOutput }
        return { code: 127, out: "" }
    }

    Component { id: panelComponent; GuidePanel { width: 720; height: 600 } }

    TestCase {
        id: tc
        name: "GuidePanel"
        when: windowShown

        function init() {
            FakeBackend.reset()
            FakeBackend.handler = host.backend
            host.loadDoc = host.doc(host.threeBindings, true)
            host.loadFails = false
            host.saveFails = false
            host.updateOutput = ""
            host.updateCode = 0
            DesktopNavigation.log = []
        }

        function make(props) {
            var p = Object.assign({ settingsBackend: host.settingsPath, updateBackend: host.updatePath }, props || {})
            var panel = createTemporaryObject(panelComponent, host, p)
            verify(panel)
            return panel
        }

        function named(item, name) {
            var all = []
            collect(item, name, all)
            return all.filter(function (v, i) { return all.indexOf(v) === i })
        }
        function collect(item, name, out) {
            if (item.objectName === name) out.push(item)
            var kids = item.children || []
            for (var i = 0; i < kids.length; i++) collect(kids[i], name, out)
            // Flickable children are its content item's children already.
            if (item.contentItem && item.contentItem !== item && !item.contentData) collect(item.contentItem, name, out)
        }
        function one(panel, name) {
            var f = named(panel, name)
            verify(f.length >= 1, "missing " + name)
            return f[0]
        }
        function shown(panel, name) {
            return named(panel, name).filter(function (i) { return i.visible })
        }
        function texts(items) { return items.map(function (i) { return i.text }) }

        // ---- AT-08
        function test_AT08_page_property() {
            var p = make({ page: "keys" })
            verify(one(p, "keysPage").visible)
            verify(!one(p, "welcomePage").visible)
            verify(!one(p, "updatesPage").visible)
            var q = make({ page: "bogus" })
            verify(one(q, "welcomePage").visible)
            verify(!one(q, "keysPage").visible)
            var r = make({ page: "updates" })
            verify(one(r, "updatesPage").visible)
            var d = make()
            verify(one(d, "welcomePage").visible)
            compare(d.title, "Guide")
        }

        function test_AT08_segmented_control_switches() {
            var p = make()
            mouseClick(one(p, "tab-keys"))
            verify(one(p, "keysPage").visible)
            wait(30)   // keep the clicks apart so they are not read as a double click
            mouseClick(one(p, "tab-updates"))
            verify(one(p, "updatesPage").visible)
            wait(30)
            mouseClick(one(p, "tab-welcome"))
            verify(one(p, "welcomePage").visible)
        }

        // ---- AT-09
        function test_AT09_rows_groups_and_search() {
            var p = make({ page: "keys" })
            tryVerify(function () { return p.loaded })
            compare(FakeBackend.callsTo("load").length, 1, "load runs once")
            compare(texts(shown(p, "keyRow")), ["Super + Return — exec kitty", "Super + Q — killactive",
                                                "Super + 1 — workspace 1"])
            compare(texts(shown(p, "groupHeader")), ["Apps & panels", "Windows", "Workspaces"])
            var field = one(p, "searchField")
            field.text = "KILL"
            compare(texts(shown(p, "keyRow")), ["Super + Q — killactive"])
            compare(texts(shown(p, "groupHeader")), ["Windows"])
            field.text = "super + 1"
            compare(shown(p, "keyRow").length, 1)
            field.text = "zzz"
            compare(shown(p, "keyRow").length, 0)
            verify(one(p, "keysEmpty").visible)
            field.text = ""
            compare(shown(p, "keyRow").length, 3)
        }

        function test_AT09_loading_text() {
            FakeBackend.hold = true
            var p = make({ page: "keys" })
            tryVerify(function () { return FakeBackend.calls.length === 1 })
            verify(one(p, "keysLoading").visible)
            compare(one(p, "keysLoading").text, "Loading…")
            FakeBackend.release()
            tryVerify(function () { return p.loaded })
            verify(!one(p, "keysLoading").visible)
        }

        function test_AT09_failure_and_try_again() {
            host.loadFails = true
            var p = make({ page: "keys" })
            tryVerify(function () { return p.loadError !== "" })
            verify(one(p, "keysError").visible)
            verify(one(p, "keysError").text.length > 0)
            var again = one(p, "tryAgain")
            verify(again.visible)
            compare(again.label, "Try again")
            host.loadFails = false
            mouseClick(again)
            tryVerify(function () { return p.loaded })
            compare(FakeBackend.callsTo("load").length, 2)
            compare(shown(p, "keyRow").length, 3)
            verify(!one(p, "tryAgain").visible)
        }

        function test_AT09_garbage_output_is_failure() {
            host.loadDoc = null   // {"settings": null}
            var p = make({ page: "keys" })
            tryVerify(function () { return p.loadError !== "" })
            verify(!p.loaded)
        }

        function test_AT09_text_is_plain() {
            host.loadDoc = host.doc([{ modifiers: [], key: "X", action: "exec",
                                       argument: "<b>bold</b> <img src=x>", flags: [] }], true)
            var p = make({ page: "keys" })
            tryVerify(function () { return p.loaded })
            var row = one(p, "keyRow")
            compare(row.textFormat, Text.PlainText)
            compare(row.text, "X — exec <b>bold</b> <img src=x>")
        }

        function test_AT09_edit_shortcuts_navigates() {
            var p = make({ page: "keys" })
            mouseClick(one(p, "editShortcuts"))
            compare(DesktopNavigation.log, [["navigate", "advancedsettings", "2"]])
        }

        // ---- AT-10
        function test_AT10_first_keys_and_all_shortcuts() {
            host.loadDoc = host.doc(host.richBindings, true)
            var p = make()
            tryVerify(function () { return p.loaded })
            compare(shown(p, "firstKeyRow").length, 6)
            var labels = []
            var rows = shown(p, "firstKeyRow")
            for (var i = 0; i < rows.length; i++) {
                var t = []
                for (var j = 0; j < rows[i].children.length; j++) t.push(rows[i].children[j].text)
                labels.push(t.join("|"))
            }
            compare(labels, ["Open a terminal|Super + Return", "Search and launch|Super + Space",
                             "Close the window|Super + Q", "Lock the screen|Super + L",
                             "Settings|Super + comma", "Screenshot|Print"])
            mouseClick(one(p, "allShortcuts"))
            compare(p.currentPage, "keys")
            verify(one(p, "keysPage").visible)
        }

        function test_AT10_missing_bindings_are_omitted() {
            var p = make()
            tryVerify(function () { return p.loaded })
            compare(shown(p, "firstKeyRow").length, 2)   // terminal and close window
        }

        function test_AT10_welcome_shows_before_load() {
            FakeBackend.hold = true
            var p = make()
            verify(one(p, "welcomePage").visible)
            compare(shown(p, "firstKeyRow").length, 0)
            FakeBackend.release()
        }

        function test_AT10_welcome_word_count() {
            var p = make()
            var words = 0
            var skip = { firstKeyRow: true }
            var all = []
            function walk(item) {
                var kids = item.children || []
                for (var i = 0; i < kids.length; i++) {
                    if (kids[i].objectName === "firstKeyRow") continue
                    if (kids[i].text !== undefined && typeof kids[i].text === "string" && kids[i].visible !== undefined)
                        all.push(kids[i].text)
                    walk(kids[i])
                }
            }
            walk(one(p, "welcomePage").contentItem)
            all.forEach(function (t) { words += t.split(/\s+/).filter(function (w) { return w !== "" }).length })
            verify(words > 20 && words <= 150, "welcome words: " + words)
        }

        // ---- AT-11
        function runCheck(p) {
            var b = one(p, "checkUpdates")
            mouseClick(b)
            tryVerify(function () { return !p.checking })
            return one(p, "updateResult").text
        }

        function test_AT11_cases() {
            var p = make({ page: "updates" })
            host.updateOutput = JSON.stringify({ enabled: false, installed: null, latest: null, update: false, error: null })
            compare(runCheck(p), "Update checks are off. Choose an update source in Settings → General.")
            host.updateOutput = JSON.stringify({ enabled: true, installed: "3.4.0", latest: "3.5.0", update: true, error: null })
            compare(runCheck(p), "Nova 3.5.0 is available (you have 3.4.0).")
            host.updateOutput = JSON.stringify({ enabled: true, installed: "3.4.0", latest: "3.4.0", update: false, error: null })
            compare(runCheck(p), "You have the latest version (3.4.0).")
            host.updateOutput = JSON.stringify({ enabled: true, installed: "3.4.0", latest: null, update: false, error: "URLError: no route\nto host" })
            compare(runCheck(p), "Could not check for updates. URLError: no route to host")
            compare(FakeBackend.callsTo(host.updatePath).length, 4)
            compare(FakeBackend.callsTo(host.updatePath)[0].command, ["python3", host.updatePath])
        }

        function test_AT11_invalid_output() {
            var p = make({ page: "updates" })
            host.updateOutput = "this is not json"
            compare(runCheck(p), "Could not check for updates.")
            host.updateOutput = ""
            compare(runCheck(p), "Could not check for updates.")
            host.updateOutput = "[1,2]"
            compare(runCheck(p), "Could not check for updates.")
            host.updateOutput = JSON.stringify({ enabled: true })
            host.updateCode = 3
            compare(runCheck(p), "Could not check for updates.")
        }

        function test_AT11_button_disabled_while_running() {
            var p = make({ page: "updates" })
            host.updateOutput = JSON.stringify({ enabled: true, installed: "1.0.0", latest: "1.0.0", update: false })
            var b = one(p, "checkUpdates")
            compare(b.label, "Check for updates")
            verify(b.enabled)
            FakeBackend.hold = true
            mouseClick(b)
            tryVerify(function () { return p.checking })
            verify(!b.enabled)
            compare(b.label, "Checking…")
            mouseClick(b)
            FakeBackend.release()
            tryVerify(function () { return !p.checking })
            verify(b.enabled)
            compare(b.label, "Check for updates")
            compare(FakeBackend.callsTo(host.updatePath).length, 1)
        }

        function test_AT11_nothing_runs_without_press() {
            var p = make({ page: "updates" })
            wait(50)
            compare(FakeBackend.callsTo(host.updatePath).length, 0)
            verify(!one(p, "updateResult").visible)
        }

        // ---- AT-12
        function test_AT12_reflects_loaded_value() {
            var p = make()
            var sw = one(p, "signInSwitch")
            verify(!sw.enabled || !p.loaded)
            tryVerify(function () { return p.loaded })
            verify(sw.enabled)
            verify(sw.checked)
            host.loadDoc = host.doc(host.threeBindings, false)
            var q = make()
            tryVerify(function () { return q.loaded })
            verify(!one(q, "signInSwitch").checked)
        }

        function test_AT12_disabled_until_loaded() {
            FakeBackend.hold = true
            var p = make()
            verify(!one(p, "signInSwitch").enabled)
            FakeBackend.release()
            tryVerify(function () { return one(p, "signInSwitch").enabled })
        }

        function test_AT12_toggle_saves_whole_document() {
            host.loadDoc = host.doc(host.threeBindings, true)
            var p = make()
            tryVerify(function () { return p.loaded })
            var sw = one(p, "signInSwitch")
            mouseClick(sw)
            tryVerify(function () { return FakeBackend.callsTo("save").length === 1 })
            tryVerify(function () { return !p.saving })
            var call = FakeBackend.callsTo("save")[0]
            compare(call.command, [host.settingsPath, "save"])
            var sent = JSON.parse(call.stdin)
            var expected = JSON.parse(JSON.stringify(host.loadDoc))
            expected.general.showGuideAtStartup = false
            compare(sent, expected)
            verify(!sw.checked)
            verify(!one(p, "signInMessage").visible)
            // toggling back saves the next change on top of the saved document
            mouseClick(sw)
            tryVerify(function () { return FakeBackend.callsTo("save").length === 2 })
            tryVerify(function () { return !p.saving })
            expected.general.showGuideAtStartup = true
            compare(JSON.parse(FakeBackend.callsTo("save")[1].stdin), expected)
            verify(sw.checked)
        }

        function test_AT12_failure_reverts() {
            host.saveFails = true
            var p = make()
            tryVerify(function () { return p.loaded })
            var sw = one(p, "signInSwitch")
            verify(sw.checked)
            mouseClick(sw)
            tryVerify(function () { return FakeBackend.callsTo("save").length === 1 })
            tryVerify(function () { return !p.saving })
            verify(sw.checked, "reverted")
            verify(one(p, "signInMessage").visible)
            verify(one(p, "signInMessage").text.length > 0)
            // a later successful save clears the message
            host.saveFails = false
            mouseClick(sw)
            tryVerify(function () { return !p.saving && FakeBackend.callsTo("save").length === 2 })
            verify(!sw.checked)
            verify(!one(p, "signInMessage").visible)
        }
    }
}
