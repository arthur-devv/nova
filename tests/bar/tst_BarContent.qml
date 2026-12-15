import QtQuick
import QtTest
import "shell/bar"
import "shell" as Shell

// Q/G level: BarContent with stub status, navigation sink, tray item.
TestCase {
    id: tc
    name: "BarContent"
    width: 1280; height: 200
    visible: true
    when: windowShown

    QtObject {
        id: nav
        property string activeWidget: "hidden"
        property var calls: []
        function navigate(c, w, a) { calls.push(c + "|" + w + "|" + a) }
    }
    QtObject {
        id: statusStub
        property var network: ({ available: true, state: "connected", kind: "wifi", name: "Lab", signal: 60 })
        property var bluetooth: ({ available: true, powered: true, connected: 2, devices: [{ name: "Buds" }, { name: "Pad" }] })
        property var keyboard: ({ layouts: ["us", "de"], short: "US", layout: "English (US)" })
        property var audio: ({ available: true, volume: 42, muted: false })
        property var power: ({ available: true, combinedPercent: 82, batteries: [{ id: "b", percent: 82, state: "discharging", minutesRemaining: 135 }] })
        property var health: null
        property var mutes: []
        function setMute(t, v) { mutes.push(t + "|" + v); return true }
    }
    QtObject {
        id: trayStub
        property var log: []
        property bool hasMenu: true
        property string title: "Stub tray"
        property string icon: ""
        function activate() { log.push("activate") }
        function secondaryActivate() { log.push("secondary") }
        function display(w, x, y) { log.push("display") }
    }
    QtObject {
        id: calStub
        property var events: []
        property bool needsSignIn: false
    }
    Component {
        id: comp
        BarContent {
            width: 1280; height: 46
            navigation: nav
            status: statusStub
            calendar: calStub
            workspaces: [{ id: 1, name: "1", windows: 1 }, { id: 3, name: "3", windows: 0 }, { id: 7, name: "7", windows: 2 }]
            activeWorkspaceId: 3
            trayItems: [trayStub]
        }
    }
    property var bar: null
    property var dispatched: []

    function test_onyxPalette() {
        var w = item("workspaceStrip").width
        bar.onyx = true
        verify(bar.onyx)
        compare(bar.colors.surface.toString(), "#090909")
        compare(item("workspaceStrip").activeColor.toString(), "#9db2e0")
        compare(item("workspaceStrip").barTheme.blue.toString(), "#cdcdcd")
        compare(item("soundText").color.toString(), "#eeeeee")
        compare(item("workspaceStrip").width, w)
        bar.onyx = false
        compare(item("workspaceStrip").barTheme, null)
        compare(bar.colors.accent, Shell.NovaColors.accent)
    }

    function resetStatus() {
        statusStub.network = { available: true, state: "connected", kind: "wifi", name: "Lab", signal: 60 }
        statusStub.bluetooth = { available: true, powered: true, connected: 2, devices: [{ name: "Buds" }, { name: "Pad" }] }
        statusStub.keyboard = { layouts: ["us", "de"], short: "US", layout: "English (US)" }
        statusStub.audio = { available: true, volume: 42, muted: false }
        statusStub.power = { available: true, combinedPercent: 82, batteries: [{ id: "b", percent: 82, state: "discharging", minutesRemaining: 135 }] }
    }
    function expandTray() { if (!bar.trayExpanded) clickItem("trayChevron") }
    function setNow(y, mo, d, h, mi, s) {
        var t = new Date(y, mo, d, h, mi, s || 0, 0)
        bar.clockNow = function () { return t }
        bar.tickClock()
    }
    function init() {
        resetStatus()
        nav.calls = []; nav.activeWidget = "hidden"; trayStub.log = []; statusStub.mutes = []; dispatched = []
        calStub.events = []; calStub.needsSignIn = false
        Shell.UiPreferences.showTray = true; Shell.UiPreferences.showMedia = true; Shell.UiPreferences.showDate = true
        Shell.UiPreferences.showCalendar = true
        Shell.StubKnobs.characterWidth = 90
        bar = createTemporaryObject(comp, tc)
        bar.hyprDispatch.connect(function (c) { tc.dispatched.push(c) })
        wait(20)
    }
    function item(n) { var o = findChild(bar, n); verify(o, "missing " + n); return o }
    function clickItem(n, button) {
        wait(20)                         // let Row layouts polish after state changes
        var o = item(n)
        var p = o.mapToItem(tc, o.width / 2, o.height / 2)
        mouseClick(tc, p.x, p.y, button === undefined ? Qt.LeftButton : button)
    }
    function last() { return nav.calls[nav.calls.length - 1] }

    function test_workspace_preview_target() {
        const one = item("workspaceButton-1")
        const three = item("workspaceButton-3")
        mouseMove(tc, 5, 100)
        mouseMove(one, 20, 15)
        compare(bar.previewButton, one)
        mouseMove(three, 20, 15)
        compare(bar.previewButton, three)
        compare(dispatched.length, 0)
        mouseMove(tc, 5, 100)
        compare(bar.previewButton, null)
        mouseMove(one, 20, 15)
        mouseClick(one, 20, 15)
        compare(bar.previewButton, null)
        compare(dispatched, ["workspace 1"])
    }

    function test_AT02_dispatch_signals() {
        clickItem("workspaceButton-4")
        compare(dispatched[0], "workspace 4")
        bar.activeWorkspaceId = 5
        bar.scrollWorkspaces(1)          // from 5, 7 present
        compare(dispatched[1], "workspace 7")
        bar.activeWorkspaceId = 1
        bar.scrollWorkspaces(-1)         // at 1: nothing
        compare(dispatched.length, 2)
        bar.activeWorkspaceId = 7
        bar.scrollWorkspaces(1)          // at the end: no wrapping
        compare(dispatched.length, 2)
    }
    function test_AT05_sound() {
        clickItem("soundItem", Qt.MiddleButton)
        compare(statusStub.mutes[0], "sink|toggle")
        clickItem("soundItem")
        compare(last(), "toggle|volume|")
        compare(item("soundItem").tooltipText, "Volume 42 %")
        statusStub.audio = { available: true, volume: 42, muted: true }
        compare(item("soundItem").tooltipText, "Muted")
        compare(item("soundText").text, "Muted")
        statusStub.audio = { available: false }
        compare(item("soundItem").visible, false)
        statusStub.audio = { available: true, volume: 42, muted: false }
        compare(item("soundItem").visible, true)
    }
    function test_AT03_AT04_AT06_visibility_and_tooltips() {
        // CR-031 L6: network only when there is no connection; no Bluetooth item
        compare(item("networkItem").visible, false)
        statusStub.network = { available: true, state: "disconnected" }
        compare(item("networkItem").visible, true)
        compare(item("networkItem").tooltipText, "Disconnected")
        clickItem("networkItem")
        compare(last(), "toggle|network|")
        statusStub.network = { available: true, state: "connected", kind: "wifi", name: "Lab", signal: 60 }
        compare(item("networkItem").visible, false)
        statusStub.network = { available: false }
        compare(item("networkItem").visible, false)
        verify(findChild(bar, "bluetoothItem") === null, "no bluetooth item")
        verify(findChild(bar, "bluetoothCount") === null, "no bluetooth count")
        compare(item("batteryItem").visible, true)
        compare(item("batteryItem").tooltipText, "2 h 15 min left")
        statusStub.power = { available: true, combinedPercent: 15, batteries: [{ id: "b", percent: 15, state: "discharging", minutesRemaining: null }] }
        compare(item("batteryText").color.toString(), Qt.color(Shell.NovaColors.warning).toString())
        compare(item("batteryItem").tooltipText, "15 % — discharging")
        statusStub.power = { available: true, combinedPercent: 8, batteries: [{ id: "b", percent: 8, state: "discharging", minutesRemaining: 10 }] }
        compare(item("batteryText").color.toString(), Qt.color(Shell.NovaColors.danger).toString())
        statusStub.power = { available: true, combinedPercent: 8, batteries: [{ id: "b", percent: 8, state: "charging", minutesRemaining: 40 }] }
        compare(item("batteryText").color.toString(), Qt.color(Shell.NovaColors.textPrimary).toString())
        compare(item("batteryIcon").showsBolt, true)
        statusStub.power = { available: true, batteries: [] }
        compare(item("batteryItem").visible, false)
    }
    function test_AT07_keyboard() {
        compare(item("keyboardItem").visible, true)
        compare(item("keyboardItem").tooltipText, "English (US)")
        clickItem("keyboardItem")
        compare(dispatched[0], "switchxkblayout current next")
        statusStub.keyboard = { layouts: ["us"], short: "US", layout: "English (US)" }
        compare(item("keyboardItem").visible, false)
        statusStub.keyboard = { layouts: ["us", "de"], short: "US", layout: "English (US)" }
    }
    function test_AT08_notifications() {
        compare(bar.unread, false)
        bar.notifModel = [{ isRead: true }, { isRead: false }]
        compare(bar.unread, true)
        compare(item("notificationsIcon").unread, true)
        bar.notifModel = [{ isRead: true }]
        compare(item("notificationsIcon").unread, false)
        bar.notifModel = null
        compare(item("notificationsIcon").unread, false)
    }
    function test_AT09_navigation() {
        var cases = [["novaButton", Qt.LeftButton, "toggle|applauncher|"],
            ["novaButton", Qt.RightButton, "toggle|controlcenter|"],
            ["agendaPill", Qt.LeftButton, "toggle|calendar|"],
            ["agendaPill", Qt.MiddleButton, "toggle|clock|"],
            ["controlCenterItem", Qt.LeftButton, "toggle|controlcenter|"],
            ["batteryItem", Qt.LeftButton, "toggle|battery|"],
            ["notificationsItem", Qt.LeftButton, "toggle|notifications|"]]
        for (var i = 0; i < cases.length; i++) {
            clickItem(cases[i][0], cases[i][1])
            compare(last(), cases[i][2], cases[i][0])
        }
        item("musicBar").openRequested(); compare(last(), "toggle|music|")
        item("characterBar").openRequested(); compare(last(), "toggle|character|")
        item("workspaceStrip").menuRequested("3"); compare(last(), "toggle|workspaces|")
        item("workspaceStrip").activateRequested("4"); compare(dispatched[0], "workspace 4")
        // selected state follows activeWidget
        statusStub.network = { available: true, state: "disconnected" }
        var map = { applauncher: "novaButton", controlcenter: "controlCenterItem", clock: "agendaPill", agenda: "agendaPill",
            network: "networkItem", volume: "soundItem",
            battery: "batteryItem", notifications: "notificationsItem" }
        for (var w in map) {
            nav.activeWidget = w
            compare(item(map[w]).selected, true, w)
            compare(item("keyboardItem").selected, false)
        }
        nav.activeWidget = "music"; compare(item("musicBar").selected, true)
        nav.activeWidget = "hidden"; compare(item("networkItem").selected, false)
        compare(item("musicBar").selected, false)
    }
    function test_AT10_AT15_geometry() {
        setNow(2026, 11, 12, 14, 32)
        calStub.events = [{summary:"Team meeting", start:"2026-12-12T14:00:00", end:"2026-12-12T15:00:00"}]
        bar.width = 1920
        bar.hasPlayer = true
        var l = item("leftGroup"), r = item("rightGroup")
        var m = item("musicBar"), agenda = item("agendaPill")
        compare(m.visible, true)
        compare(m.parent, r)
        function besideCalendar() { return agenda.x === m.x + m.width + r.spacing }
        tryVerify(besideCalendar)
        verify(r.x >= l.x + l.width)
        // AT-09: widen the left group; hide order music, line, word, date
        var seen = []
        var lastFit = 0
        for (var w = 90; w < 1700; w += 10) {
            Shell.StubKnobs.characterWidth = w
            wait(10)
            function note(n, hidden) { if (hidden && seen.indexOf(n) < 0) seen.push(n) }
            note("music", !item("musicBar").visible)
            note("line", !item("agendaLine").visible)
            note("word", !item("agendaLabel").visible)
            note("date", !item("dateText").visible)
            if (item("musicBar").visible) verify(besideCalendar(), "beside calendar at " + w)
            if (seen.length === 4 && w > lastFit + 10) break   // nothing left to hide: overlap is unavoidable
            if (l.x + l.width <= r.x) lastFit = w
            else verify(seen.length === 4, "no overlap at " + w)
        }
        compare(seen.join(","), "music,line,word,date")
    }
    function test_AT14_preferences() {
        compare(item("trayGroup").visible, true)
        Shell.UiPreferences.showTray = false
        compare(item("trayGroup").visible, false)
        Shell.UiPreferences.showMedia = false
        compare(item("musicBar").visible, false)
        Shell.UiPreferences.showDate = false
        compare(item("dateText").visible, false)
        bar.hasPlayer = false
        Shell.UiPreferences.showMedia = true
        compare(item("musicBar").visible, false)
    }
    function test_AT16_tray() {
        expandTray()
        clickItem("trayItem-0")
        compare(trayStub.log[0], "activate")
        clickItem("trayItem-0", Qt.RightButton)
        compare(trayStub.log[1], "display")
    }
    function test_AT18_clock() {
        var t = new Date(2026, 5, 1, 14, 32, 15, 500)
        bar.clockNow = function () { return t }
        bar.twelveHour = false
        bar.tickClock()
        compare(bar.clockTimer.interval, 44500)
        compare(item("agendaTime").text, "14:32")
        bar.twelveHour = true
        compare(item("agendaTime").text, "2:32 PM")
        verify(bar.clockTimer.running)
        compare(bar.clockTimer.repeat, false)
    }
    function test_health_item() {
        // CR-110: hidden unless the last health check found a warning
        compare(item("healthItem").visible, false)
        statusStub.health = { available: true, overall: "ok", count: 0, headline: "" }
        compare(item("healthItem").visible, false)
        statusStub.health = { available: true, overall: "info", count: 0, headline: "" }
        compare(item("healthItem").visible, false)
        statusStub.health = { available: true, overall: "warn", count: 1, headline: "Your main drive is 91% full" }
        compare(item("healthItem").visible, true)
        compare(item("healthItem").critical, false)
        verify(item("healthItem").Accessible.name.indexOf("91% full") > 0)
        clickItem("healthItem")
        compare(last(), "toggle|settings|health")
        statusStub.health = { available: true, overall: "critical", count: 1, headline: "Drive problem" }
        compare(item("healthItem").critical, true)
        Shell.AuroraControl.preferences = { hideHealthFromBar: true }
        compare(item("healthItem").visible, false)
        statusStub.health = { available: true, overall: "warn" }
        compare(item("healthItem").visible, false)
        Shell.AuroraControl.preferences = { hideHealthFromBar: false }
        compare(item("healthItem").visible, true)
        statusStub.health = null
        compare(item("healthItem").visible, false)
    }
    function test_AT12_AT17_accessibility_and_focus() {
        statusStub.network = { available: true, state: "disconnected" }
        expandTray()
        var names = ["novaButton", "agendaPill", "trayChevron", "keyboardItem", "networkItem",
                     "soundItem", "batteryItem", "notificationsItem", "controlCenterItem", "trayItem-0"]
        for (var i = 0; i < names.length; i++) {
            var o = item(names[i])
            verify(o.Accessible.name.length > 0, names[i] + " name")
            verify(o.activeFocusOnTab, names[i] + " focusable")
            verify(o.width >= Shell.NovaScale.px(32) && o.height >= Shell.NovaScale.px(32), names[i] + " size")
        }
        verify(item("workspaceStrip").height >= Shell.NovaScale.px(32))
        // Tab order, left to right, among the BarItems
        var order = ["novaButton", "agendaPill", "trayChevron", "trayItem-0", "keyboardItem", "networkItem",
                     "soundItem", "batteryItem", "notificationsItem", "controlCenterItem"]
        var seen = []
        var lastFit = 0
        bar.forceActiveFocus()
        item("novaButton").forceActiveFocus()
        seen.push("novaButton")
        for (var k = 0; k < 40 && seen.length < order.length; k++) {
            keyClick(Qt.Key_Tab)
            for (var j = 0; j < order.length; j++)
                if (item(order[j]).activeFocus && seen.indexOf(order[j]) < 0) {
                    seen.push(order[j])
                    verify(item(order[j]).focusRingVisible, order[j] + " ring")
                }
        }
        compare(seen.join(","), order.join(","))
        // Focus order must follow x order.
        var xs = seen.map(function (n) { var o = item(n); return o.mapToItem(bar, 0, 0).x })
        for (var m = 1; m < xs.length; m++) verify(xs[m] > xs[m - 1], "left to right")
    }
    function test_AT17_no_hover_labels() {
        var o = item("soundItem")
        var p = o.mapToItem(tc, o.width / 2, o.height / 2)
        mouseMove(tc, p.x, p.y)
        verify(o.hovered)
        wait(800)
        compare(findChild(bar, "stubTooltip"), null)
        compare(o.Accessible.description, o.tooltipText)
        mouseMove(tc, 5, 100)
    }

    // ---- CR-031 -----------------------------------------------------------
    function test_AT04_agenda_pill() {
        setNow(2026, 11, 12, 14, 32)
        bar.twelveHour = false
        calStub.events = [{ summary: "Standup", start: "2026-12-12T14:00:00", end: "2026-12-12T15:00:00", allDay: false }]
        compare(item("agendaTime").text, "14:32")
        // the event title takes the place of the word "Calendar"
        compare(item("agendaLabel").text, "Standup")
        compare(item("agendaLabel").visible, true)
        compare(item("agendaLine").text, "now")
        compare(item("agendaPill").tooltipText, "Standup · now")
        calStub.needsSignIn = true
        compare(item("agendaLine").text, "now")
        calStub.needsSignIn = false
        calStub.events = [{ summary: "A very long meeting title that surely does not fit into the pill at all, really", start: "2026-12-12T09:00:00", end: "2026-12-12T10:00:00", allDay: false }]
        compare(item("agendaLabel").text, "Calendar")
        compare(item("agendaLine").text, "")
        compare(item("agendaLine").visible, false)
        compare(item("agendaDivider2").visible, false)
        calStub.events = [{ summary: "A very long meeting title that surely does not fit into the pill at all, really", start: "2026-12-12T14:40:00", end: "2026-12-12T15:00:00", allDay: false }]
        compare(item("agendaLine").text, "in 8 min")
        verify(item("agendaLabel").width <= Shell.NovaScale.px(220))
        verify(item("agendaLabel").truncated)
        Shell.UiPreferences.showCalendar = false
        compare(item("agendaLabel").visible, false)
        compare(item("agendaLine").visible, false)
        compare(item("agendaDivider1").visible, false)
        compare(item("agendaTime").text, "14:32")
        clickItem("agendaPill"); compare(last(), "toggle|calendar|")
        clickItem("agendaPill", Qt.MiddleButton); compare(last(), "toggle|clock|")
        verify(item("agendaPill").height === Shell.NovaScale.px(32))
        compare(item("agendaPill").cornerRadius, item("agendaPill").height / 2)
    }
    function test_AT05_tray_chevron() {
        compare(item("trayChevron").visible, true)
        compare(item("tray").visible, false)
        compare(item("trayItem-0").visible, false)
        compare(bar.trayExpanded, false)
        var collapsed = item("trayChevronIcon").body
        clickItem("trayChevron")
        compare(bar.trayExpanded, true)
        compare(item("trayItem-0").visible, true)
        verify(item("trayChevronIcon").body !== collapsed, "chevron flips")
        clickItem("trayChevron")
        compare(bar.trayExpanded, false)
        compare(item("trayItem-0").visible, false)
        compare(item("trayChevronIcon").body, collapsed)
        bar.trayItems = []
        compare(item("trayChevron").visible, false)
    }
    function test_AT07_sound_text() {
        statusStub.audio = { available: true, volume: 0.8, muted: false }
        compare(item("soundText").text, "80%")
        statusStub.audio = { available: true, volume: 42, muted: false }
        compare(item("soundText").text, "42%")
        statusStub.audio = { available: true, volume: 0.8, muted: true }
        compare(item("soundText").text, "Muted")
        compare(item("soundText").color.toString(), Qt.color(Shell.NovaColors.textPrimary).toString())
    }
    function test_AT08_date_and_control_centre() {
        setNow(2026, 11, 12, 10, 0)
        compare(item("dateText").text, "Sat, 12 Dec")
        var control = item("controlCenterItem")
        var fullWidth = control.width
        verify(findChild(control, "dateText") !== null)
        clickItem("dateText"); compare(last(), "toggle|controlcenter|")
        clickItem("slidersIcon"); compare(last(), "toggle|controlcenter|")
        compare(nav.calls.length, 2)
        nav.activeWidget = "controlcenter"
        verify(control.selected)
        verify(item("dateDivider").visible)
        Shell.UiPreferences.showDate = false
        compare(item("dateText").visible, false)
        verify(control.visible)
        tryVerify(function() { return control.width < fullWidth })
        clickItem("slidersIcon"); compare(nav.calls.length, 3)
        compare(item("slidersIcon").body.split("<circle").length - 1, 3)
    }
}
