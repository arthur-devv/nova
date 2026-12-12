import QtQuick
import QtTest
import "settings"
import "." as Stage

// Q-level acceptance tests AT-08 .. AT-15 (headless, fake back end).
Item {
    id: top
    width: 880; height: 640

    function baseSettings() {
        return {
            version: 2,
            general: { workspaceCount: 5, showGuideAtStartup: true, showHelpButton: true },
            interface: { scale: 1.0 },
            wallpaper: { folder: "~/Pictures/Wallpapers" },
            keyboard: { layouts: ["us"], options: [] },
            updates: { source: "", channel: "stable" },
            keybindings: { mainModifier: "SUPER", list: [
                { modifiers: ["MAIN"], key: "Q", action: "killactive", argument: "", flags: [] },
                { modifiers: ["MAIN", "SHIFT"], key: "Return", action: "exec", argument: "kitty", flags: [] } ] },
            startup: [{ command: "waybar", shell: false }],
            monitors: [],
            legacy: { keep: [1, 2, 3] },
            futureKey: "x"
        }
    }
    function reply(s, diags) {
        return JSON.stringify({ path: "/x/settings.json", exists: true, settings: s,
                                diagnostics: diags || [], actions: ["exec", "killactive", "workspace"] })
    }
    function scenario(extra) {
        var f = Stage.FakeBackend
        f.reset()
        f.loadReply = reply(baseSettings())
        f.defaultsReply = JSON.stringify({ keybindings: { mainModifier: "ALT", list: [
            { modifiers: ["MAIN"], key: "T", action: "exec", argument: "term", flags: [] } ] } })
        for (var k in extra) f[k] = extra[k]
    }
    Component { id: cmp; SettingsPopup { width: 880; height: 640 } }

    TestCase {
        name: "SettingsEditor"
        when: windowShown

        function make(props, extra, wait) {
            scenario(extra)
            var o = cmp.createObject(top, props || {})
            verify(o !== null)
            if (wait !== false) tryVerify(function () { return !o.busy }, 8000)
            return o
        }
        function find(item, name) {
            if (!item) return null
            if (item.objectName === name) return item
            var kids = []
            if (item.children) for (var i = 0; i < item.children.length; i++) kids.push(item.children[i])
            if (item.contentItem) kids.push(item.contentItem)
            for (var j = 0; j < kids.length; j++) { var r = find(kids[j], name); if (r) return r }
            return null
        }

        function test_at08_tabs() {
            var c = make({ embedded: true, currentTab: 2 })
            verify(find(c, "layout0").visible, "layouts visible")
            verify(find(c, "addBinding").visible, "bindings visible")
            verify(!find(c, "tabBar").visible, "no tab bar when embedded")
            verify(!find(c, "workspaceCount").visible)
            c.currentTab = 1
            verify(find(c, "workspaceCount").visible, "tab 1 shows General")
            c.currentTab = "4"
            verify(find(c, "addStartup").visible, "string 4 shows Start-up")
            c.currentTab = "3"
            verify(find(c, "addMonitor").visible)
            c.currentTab = "x"
            verify(find(c, "workspaceCount").visible)
            c.currentTab = 9
            verify(find(c, "workspaceCount").visible)
            c.destroy()

            var s = make({ embedded: false })
            verify(find(s, "tabBar").visible)
            compare(find(s, "tabBar").children.length >= 4, true)
            verify(find(s, "tab0") && find(s, "tab2") && find(s, "tab3") && find(s, "tab4"))
            verify(find(s, "workspaceCount").visible)
            find(s, "tab4").clicked()
            verify(find(s, "addStartup").visible)
            find(s, "tab2").clicked()
            verify(find(s, "addBinding").visible)
            compare(s.title, "Advanced settings")
            s.destroy()
        }

        function test_at09_loading() {
            var c = make({}, { delay: 400 }, false)
            verify(c.busy, "busy while loading")
            verify(find(c, "loadingText").visible)
            tryVerify(function () { return !c.busy }, 8000)
            verify(!find(c, "loadingText").visible)
            compare(c.getValue("general.workspaceCount"), 5)
            c.destroy()

            var f = make({}, { loadFail: true })
            verify(find(f, "loadError").visible)
            verify(find(f, "tryAgainButton").visible)
            verify(!f.editable)
            Stage.FakeBackend.loadFail = false
            find(f, "tryAgainButton").clicked()
            tryVerify(function () { return f.draft !== null && !f.busy }, 8000)
            verify(!find(f, "loadError").visible)
            f.destroy()

            var d = make({}, { loadReply: reply(baseSettings(), [{ level: "warning", pointer: "", message: "the file does not exist; defaults apply" }]) })
            verify(find(d, "loadNotice").visible)
            find(d, "dismissNotice").clicked()
            verify(!find(d, "loadNotice").visible)
            d.destroy()
        }

        function test_at10_dirty_reset() {
            var c = make({ embedded: true })
            verify(!c.dirty)
            verify(!find(c, "saveButton").enabled)
            verify(!find(c, "revertButton").enabled)
            c.setValue("general.workspaceCount", 8)
            verify(c.dirty)
            verify(find(c, "saveButton").enabled)
            verify(find(c, "revertButton").enabled)
            c.setValue("general.workspaceCount", 5)
            verify(!c.dirty, "back to the original value is clean")
            // through the UI control
            var sb = find(c, "workspaceCount")
            for (var n = 0; n < 4; n++) { sb.increase(); sb.valueModified() }
            compare(c.getValue("general.workspaceCount"), 9)
            verify(c.dirty)
            c.reset()
            compare(c.getValue("general.workspaceCount"), 5)
            compare(sb.value, 5)
            verify(!c.dirty)
            find(c, "showGuide").toggle(); find(c, "showGuide").toggled()
            verify(c.dirty)
            find(c, "revertButton").clicked()
            verify(!c.dirty)
            compare(c.getValue("general.showGuideAtStartup"), true)
            var wf = find(c, "wallpaperFolder")
            wf.text = "/data/pics"; wf.textEdited()
            compare(c.getValue("wallpaper.folder"), "/data/pics")
            verify(c.dirty)
            c.reset()
            c.destroy()
        }

        function test_at11_conflicts() {
            var s = baseSettings()
            s.keybindings.list.push({ modifiers: ["SUPER"], key: "Q", action: "exec", argument: "x", flags: [] })
            var c = make({ embedded: true, currentTab: 2 }, { loadReply: reply(s) })
            c.setValue("general.workspaceCount", 6)
            verify(find(c, "conflictMark0").visible && find(c, "conflictMark2").visible, "both rows flagged")
            verify(!find(c, "saveButton").enabled)
            verify(c.hasErrors)
            c.edit(function (d) { d.keybindings.list.splice(2, 1) })
            verify(!c.hasErrors)
            verify(find(c, "saveButton").enabled)
            // main modifier ALT also resolves the conflict
            c.edit(function (d) { d.keybindings.list.push({ modifiers: ["SUPER"], key: "Q", action: "exec", argument: "", flags: [] }) })
            verify(!find(c, "saveButton").enabled)
            c.setMainModifier("ALT")
            verify(find(c, "saveButton").enabled)
            c.destroy()
        }

        function test_at12_save() {
            var c = make({ embedded: true })
            c.setValue("general.workspaceCount", 7)
            find(c, "saveButton").clicked()
            verify(c.busy)
            tryVerify(function () { return !c.busy }, 8000)
            verify(!c.dirty)
            compare(find(c, "noticeText").text, "Saved")
            var sent = JSON.parse(Stage.FakeBackend.lastSaveInput)
            compare(sent.general.workspaceCount, 7)
            compare(sent.futureKey, "x")
            compare(sent.legacy.keep, [1, 2, 3])
            compare(sent.keybindings.list.length, 2)
            compare(c.loaded.futureKey, "x")
            verify(Stage.FakeBackend.commandWasList)
            c.destroy()

            var f = make({ embedded: true }, { saveFail: true })
            f.setValue("general.workspaceCount", 7)
            f.save()
            tryVerify(function () { return !f.busy }, 8000)
            verify(f.dirty, "draft kept")
            compare(f.getValue("general.workspaceCount"), 7)
            var dg = find(f, "saveDiagnostic")
            verify(dg !== null && dg.visible)
            verify(dg.text.indexOf("is not a layout name") >= 0)
            verify(dg.text.indexOf("layouts") >= 0, "pointer is shown")
            verify(find(f, "noticeText").text !== "Saved")
            f.destroy()
        }

        function test_at13_restore() {
            var c = make({ embedded: true, currentTab: 2 })
            var before = JSON.stringify(c.bindingList)
            find(c, "restoreBindings").clicked()
            verify(find(c, "restoreConfirm").visible)
            find(c, "restoreNo").clicked()
            verify(!find(c, "restoreConfirm").visible)
            compare(JSON.stringify(c.bindingList), before)
            verify(!c.dirty)
            find(c, "restoreBindings").clicked()
            find(c, "restoreYes").clicked()
            tryVerify(function () { return c.bindingList.length === 1 }, 8000)
            compare(c.bindingList[0].key, "T")
            compare(c.mainModifier, "ALT")
            verify(c.dirty)
            c.destroy()
        }

        function test_at14_keyboard_startup() {
            var c = make({ embedded: true, currentTab: 2 })
            find(c, "addLayout").clicked()
            compare(c.layoutList.length, 2)
            verify(find(c, "layoutError1").text !== "", "empty layout flagged")
            verify(!find(c, "saveButton").enabled)
            var f = find(c, "layout1"); f.text = "de"; f.textEdited()
            compare(c.layoutList[1], "de")
            compare(find(c, "layoutError1").text, "")
            verify(find(c, "saveButton").enabled)
            find(c, "layoutUp1").clicked()
            compare(c.layoutList.join(","), "de,us")
            find(c, "layoutDown0").clicked()
            compare(c.layoutList.join(","), "us,de")
            f = find(c, "layout1"); f.text = "DE!"; f.textEdited()
            verify(find(c, "layoutError1").text !== "")
            verify(!find(c, "saveButton").enabled)
            find(c, "layoutRemove1").clicked()
            compare(c.layoutList.length, 1)
            compare(c.removeLayout(0), false, "last layout refused")
            compare(c.layoutList.length, 1)
            verify(!c.dirty)
            find(c, "addOption").clicked()
            verify(find(c, "optionError0").text !== "")
            f = find(c, "option0"); f.text = "caps:escape"; f.textEdited()
            compare(find(c, "optionError0").text, "")
            compare(c.optionList[0], "caps:escape")
            find(c, "optionRemove0").clicked()
            compare(c.optionList.length, 0)

            c.currentTab = 4
            find(c, "addStartup").clicked()
            compare(c.startupList.length, 2)
            verify(find(c, "startupError1").text !== "", "empty command flagged")
            verify(!find(c, "saveButton").enabled)
            f = find(c, "startupCommand1"); f.text = "nm-applet"; f.textEdited()
            verify(find(c, "saveButton").enabled)
            find(c, "startupUp1").clicked()
            compare(c.startupList[0].command, "nm-applet")
            find(c, "startupDown0").clicked()
            compare(c.startupList[1].command, "nm-applet")
            var sh = find(c, "startupShell1"); sh.toggle(); sh.toggled()
            compare(c.startupList[1].shell, true)
            find(c, "startupRemove1").clicked()
            compare(c.startupList.length, 1)
            verify(!c.dirty)
            c.destroy()
        }

        function test_at14b_binding_form() {
            var c = make({ embedded: true, currentTab: 2 })
            c.beginBindingEdit(0)
            verify(find(c, "bindingForm") !== null)
            c.cancelBindingEdit()
            verify(find(c, "bindingForm") === null)
            c.beginNewBinding()
            c.editBinding = { modifiers: ["MAIN"], key: "F", action: "togglefloating", argument: "", flags: [] }
            verify(c.applyBindingEdit())
            compare(c.bindingList.length, 3)
            verify(c.dirty)
            c.duplicateBinding(2)
            compare(c.bindingList.length, 4)
            verify(find(c, "conflictMark2") !== null && find(c, "conflictMark2").visible)
            c.removeBinding(3)
            compare(c.bindingList.length, 3)
            c.destroy()
        }

        function test_at15_many_bindings() {
            var s = baseSettings()
            var list = []
            for (var i = 0; i < 500; i++)
                list.push({ modifiers: ["MAIN", "ALT"], key: "code:" + (10 + i), action: "exec",
                            argument: (i === 321 ? "needle-prog" : "prog" + i), flags: [] })
            s.keybindings.list = list
            var t0 = Date.now()
            var c = make({ embedded: true, currentTab: 2 }, { loadReply: reply(s) })
            compare(c.bindingList.length, 500)
            compare(c.filtered.length, 500)
            verify(!c.hasErrors)
            c.search = "needle"
            compare(c.filtered.length, 1)
            compare(c.filtered[0], 321)
            c.search = "ALT + code:10"
            verify(c.filtered.length >= 1)
            c.search = "nothing-matches"
            compare(c.filtered.length, 0)
            c.search = ""
            compare(c.filtered.length, 500)
            verify(Date.now() - t0 < 15000)
            c.destroy()
        }
    }
}
