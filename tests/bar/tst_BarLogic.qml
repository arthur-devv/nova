import QtQuick
import QtTest
import "BarLogic.js" as Logic

// U level: pure mapping logic.
TestCase {
    name: "BarLogic"

    function ws(ids) { return ids.map(function (i) { return { id: i, name: String(i), windows: 0 } }) }

    function test_AT01_workspace_model() {
        var existing = [
            { id: 1, name: "1", windows: 2 }, { id: 3, name: "3", windows: 1 },
            { id: 7, name: "7", windows: 0 }, { id: -98, name: "special:x", windows: 1 },
            { id: 12, name: "web", windows: 1 }, { id: 11, name: "11", windows: 1 }]
        var m = Logic.buildWorkspaces(existing, 3)
        compare(m.map(function (e) { return e.wsId }).join(","), "1,2,3,4,5,7")
        compare(m[0].wsState, "occupied")
        compare(m[1].wsState, "empty")
        compare(m[2].wsState, "active")
        compare(m[5].wsState, "empty")
        compare(Logic.activeIndex(m), 2)
        // named workspace using a numeric-looking id but a different name
        compare(Logic.buildWorkspaces([{ id: 8, name: "web", windows: 1 }], 1).length, 5)
        // string ids, up to 10
        compare(Logic.buildWorkspaces([{ id: "10", name: "10", windows: 1 }], 10).length, 6)
    }
    function test_AT02_scroll_and_dispatch() {
        var m = Logic.buildWorkspaces(ws([7]), 5)
        compare(Logic.scrollTarget(m, 4, 1), "7")
        compare(Logic.scrollTarget(m, 0, -1), null)
        compare(Logic.scrollTarget(m, 5, 1), null)
        compare(Logic.workspaceDispatch("4"), "workspace 4")
        compare(Logic.workspaceDispatch("4; exit"), "")
    }
    function test_AT03_network() {
        var bars = [[0, 1], [24, 1], [25, 2], [49, 2], [50, 3], [74, 3], [75, 4], [100, 4]]
        for (var i = 0; i < bars.length; i++)
            compare(Logic.networkInfo({ available: true, state: "connected", kind: "wifi", name: "Lab", signal: bars[i][0] }).bars, bars[i][1])
        var w = Logic.networkInfo({ available: true, state: "connected", kind: "wifi", name: "Lab", signal: 60 })
        compare(w.icon, "wifi"); compare(w.bars, 3); compare(w.tooltip, "Connected to Lab")
        compare(Logic.networkInfo({ available: true, state: "connected", kind: "ethernet", name: "Wired" }).icon, "ethernet")
        var v = Logic.networkInfo({ available: true, state: "connected", kind: "vpn", name: "Work VPN" })
        compare(v.badge, "vpn"); compare(v.tooltip, "Connected to Work VPN")
        var d = Logic.networkInfo({ available: true, state: "disconnected", kind: null, signal: null })
        compare(d.icon, "disconnected"); compare(d.bars, 0); compare(d.tooltip, "Disconnected")
        compare(Logic.networkInfo({ available: true, state: "disconnected", airplane: true }).icon, "airplane")
        compare(Logic.networkInfo({ available: false }).visible, false)
        compare(Logic.networkInfo(null).visible, false)
        compare(Logic.networkInfo({ available: true, state: "unavailable" }).visible, false)
    }
    function test_AT04_bluetooth() {
        compare(Logic.bluetoothInfo({ available: false }).visible, false)
        var off = Logic.bluetoothInfo({ available: true, powered: false, connected: 0, devices: [] })
        compare(off.visible, true); compare(off.filled, false); compare(off.count, 0)
        var on = Logic.bluetoothInfo({ available: true, powered: true, connected: 5,
            devices: ["a", "b", "c", "d", "e"].map(function (n) { return { name: n } }) })
        compare(on.filled, true); compare(on.count, 5); compare(on.tooltip, "a, b, c +2")
        compare(Logic.bluetoothInfo({ available: true, powered: true, connected: 2,
            devices: [{ name: "x" }, { name: "y" }] }).tooltip, "x, y")
    }
    function test_AT05_sound_tooltip() {
        compare(Logic.soundTooltip({ volume: 42, muted: false }), "Volume 42 %")
        compare(Logic.soundTooltip({ volume: 42, muted: true }), "Muted")
    }
    function test_AT06_battery() {
        function bat(p, state, mins) { return { available: true, combinedPercent: p, batteries: [{ id: "b", percent: p, state: state, minutesRemaining: mins }] } }
        compare(Logic.batteryInfo({ available: true, batteries: [] }).visible, false)
        compare(Logic.batteryInfo(null).visible, false)
        compare(Logic.batteryInfo(bat(15, "discharging", 60)).band, "warning")
        compare(Logic.batteryInfo(bat(8, "discharging", 60)).band, "error")
        compare(Logic.batteryInfo(bat(19, "discharging", 60)).band, "warning")
        compare(Logic.batteryInfo(bat(9, "discharging", 60)).band, "error")
        compare(Logic.batteryInfo(bat(50, "discharging", 60)).band, "normal")
        var c = Logic.batteryInfo(bat(8, "charging", 40))
        compare(c.charging, true); compare(c.band, "normal")
        compare(c.tooltip, "Full in 40 min")
        compare(Logic.batteryInfo(bat(60, "discharging", 135)).tooltip, "2 h 15 min left")
        compare(Logic.batteryInfo(bat(60, "discharging", 120)).tooltip, "2 h left")
        compare(Logic.batteryInfo(bat(82, "discharging", null)).tooltip, "82 % — discharging")
        compare(Logic.batteryInfo(bat(82, "discharging", null)).text, "82%")
        // charging if any battery charges
        var two = { available: true, combinedPercent: 30, batteries: [
            { id: "a", percent: 20, state: "discharging", minutesRemaining: 5 },
            { id: "b", percent: 40, state: "charging", minutesRemaining: null }] }
        compare(Logic.batteryInfo(two).charging, true)
    }
    function test_AT07_keyboard() {
        compare(Logic.keyboardInfo({ layouts: ["us"], short: "US", layout: "English (US)" }).visible, false)
        var k = Logic.keyboardInfo({ layouts: ["us", "de"], short: "US", layout: "English (US)" })
        compare(k.visible, true); compare(k.text, "US"); compare(k.tooltip, "English (US)")
        compare(Logic.keyboardInfo(null).visible, false)
    }
    function test_AT08_unread() {
        compare(Logic.hasUnread([{ isRead: true }, { isRead: false }]), true)
        compare(Logic.hasUnread([{ isRead: true }]), false)
        compare(Logic.hasUnread(null), false)
        compare(Logic.hasUnread([]), false)
    }
    function test_clock() {
        compare(Logic.is12Hour("h:mm AP"), true)
        compare(Logic.is12Hour("HH:mm"), false)
        compare(Logic.is12Hour("HH:mm 'at'"), false)
        compare(Logic.msToNextMinute(new Date(2026, 0, 1, 10, 0, 30, 250)), 29750)
        compare(Logic.msToNextMinute(new Date(2026, 0, 1, 10, 0, 0, 0)), 60000)
    }
    function test_AT10_plan() {
        // total 1000, margin 16, gap 8, clock 60, date 90, music 300
        var wide = Logic.centrePlan(1920, 300, 300, 16, 8, 60, 90, 300, true, true)
        verify(wide.music && wide.date && wide.fits)
        // full centre width 60+90+8+300=458 -> half 229; room = 500-324 = 176... try mid width
        var mid = Logic.centrePlan(800, 150, 150, 16, 8, 60, 90, 300, true, true)
        compare(mid.music, false); compare(mid.date, true)
        var narrow = Logic.centrePlan(400, 150, 150, 16, 8, 60, 90, 300, true, true)
        compare(narrow.music, false); compare(narrow.date, false)
        // unequal sides: the wider one decides
        var uneven = Logic.centrePlan(1000, 420, 100, 16, 8, 60, 90, 300, true, false)
        compare(uneven.date, false)
        // wanted-ness
        var off = Logic.centrePlan(1920, 100, 100, 16, 8, 60, 90, 300, false, false)
        compare(off.music, false); compare(off.date, false)
    }

    // ---- CR-031 -----------------------------------------------------------
    function ev(summary, start, end, allDay) { return { summary: summary, start: start, end: end, allDay: !!allDay } }
    property var noon: new Date(2026, 11, 12, 12, 0, 0, 0)

    function test_AT03_agenda_line() {
        var A = Logic.agendaLine, n = noon
        compare(A([], false, n, false), "")
        compare(A(null, false, n, false), "")
        // sign-in warnings stay in calendar settings
        compare(A([ev("X", "2026-12-12T11:00:00", "2026-12-12T13:00:00")], true, n, false), "X · now")
        // running: earliest start, ties by summary
        compare(A([ev("B", "2026-12-12T11:30:00", "2026-12-12T13:00:00"), ev("A", "2026-12-12T11:00:00", "2026-12-12T13:00:00")], false, n, false), "A · now")
        compare(A([ev("Zed", "2026-12-12T11:00:00", "2026-12-12T13:00:00"), ev("Alf", "2026-12-12T11:00:00", "2026-12-12T13:00:00")], false, n, false), "Alf · now")
        // upcoming
        compare(A([ev("Call", "2026-12-12T12:24:30", "2026-12-12T13:00:00")], false, n, false), "Call · in 25 min")
        compare(A([ev("Call", "2026-12-12T12:00:30", "2026-12-12T13:00:00")], false, n, false), "Call · in 1 min")
        compare(A([ev("Call", "2026-12-12T13:00:00", "2026-12-12T14:00:00")], false, n, false), "Call · in 60 min")
        compare(A([ev("Call", "2026-12-12T13:00:01", "2026-12-12T14:00:00")], false, n, false), "Call · 13:00")
        compare(A([ev("Call", "2026-12-12T15:05:00", "2026-12-12T16:00:00")], false, n, false), "Call · 15:05")
        compare(A([ev("Call", "2026-12-12T15:05:00", "2026-12-12T16:00:00")], false, n, true), "Call · 3:05 PM")
        // running beats upcoming; tomorrow ignored; ended ignored
        compare(A([ev("Soon", "2026-12-12T12:10:00", "2026-12-12T12:20:00"), ev("Now", "2026-12-12T11:00:00", "2026-12-12T12:30:00")], false, n, false), "Now · now")
        compare(A([ev("Old", "2026-12-12T08:00:00", "2026-12-12T09:00:00"), ev("Tmrw", "2026-12-13T08:00:00", "2026-12-13T09:00:00")], false, n, false), "")
        // all-day
        compare(A([ev("Holiday", "2026-12-12", "2026-12-13", true)], false, n, false), "Holiday · today")
        compare(A([ev("Away", "2026-12-10", "2026-12-15", true)], false, n, false), "Away · today")
        compare(A([ev("Yesterday", "2026-12-11", "2026-12-12", true)], false, n, false), "")
        // parts: the title and timing the pill shows separately
        compare(Logic.agendaParts([], false, n, false), null)
        compare(Logic.agendaParts([ev("Call", "2026-12-12T12:24:30", "2026-12-12T13:00:00")], false, n, false).title, "Call")
        compare(Logic.agendaParts([ev("Call", "2026-12-12T12:24:30", "2026-12-12T13:00:00")], false, n, false).when, "in 25 min")
        compare(Logic.agendaParts([ev("  ", "2026-12-12T11:00:00", "2026-12-12T13:00:00")], false, n, false).title, "(no title)")
        compare(A([ev("Holiday", "2026-12-12", "2026-12-13", true), ev("Call", "2026-12-12T15:05:00", "2026-12-12T16:00:00")], false, n, false), "Call · 15:05")
        // empty summary
        compare(A([ev("", "2026-12-12T11:00:00", "2026-12-12T13:00:00")], false, n, false), "(no title) · now")
        compare(A([{ start: "2026-12-12T11:00:00", end: "2026-12-12T13:00:00" }], false, n, false), "(no title) · now")
        // malformed input is ignored without throwing
        var bad = [null, undefined, 5, "x", {}, { summary: "a" }, ev("b", "nonsense", "2026-12-12T13:00:00"),
            ev("c", "2026-12-12T11:00:00", "2026-31-99"), ev("d", "2026-02-31T11:00:00", "2026-12-12T13:00:00"),
            { summary: 7, start: 1, end: 2 }, ev("e", "2026-12-12T13:00:00", "2026-12-12T12:00:00")]
        compare(A(bad, false, n, false), "")
        compare(A("not a list", false, n, false), "")
        compare(A(bad.concat([ev("Ok", "2026-12-12T11:00:00", "2026-12-12T13:00:00")]), false, n, false), "Ok · now")
        // extra fields tolerated; zoned timestamps accepted
        compare(A([{ summary: "Z", start: "2026-12-12T11:00:00", end: "2026-12-12T13:00:00", allDay: false, id: 1, extra: {} }], false, n, false), "Z · now")
    }
    function test_clock_format_and_sound_text() {
        compare(Logic.formatClock(new Date(2026, 0, 1, 0, 5), false), "00:05")
        compare(Logic.formatClock(new Date(2026, 0, 1, 0, 5), true), "12:05 AM")
        compare(Logic.formatClock(new Date(2026, 0, 1, 12, 5), true), "12:05 PM")
        compare(Logic.formatClock(new Date(2026, 0, 1, 23, 59), true), "11:59 PM")
        compare(Logic.soundText({ volume: 0.8, muted: false }), "80%")
        compare(Logic.soundText({ volume: 80, muted: false }), "80%")
        compare(Logic.soundText({ volume: 0, muted: false }), "0%")
        compare(Logic.soundText({ volume: 0.8, muted: true }), "Muted")
        compare(Logic.soundText(null), "")
        compare(Logic.networkOffline(Logic.networkInfo({ available: true, state: "disconnected" })), true)
        compare(Logic.networkOffline(Logic.networkInfo({ available: true, state: "connected", kind: "wifi", signal: 50 })), false)
        compare(Logic.networkOffline(Logic.networkInfo(null)), false)
    }
    function test_AT09_crowding_plan() {
        var W = { left: 300, right: 700, music: 300, agendaLine: 200, calendarWord: 90, date: 80, margin: 16, gap: 8 }
        function hid(avail) { var p = Logic.crowdingPlan(avail, W); return [p.music, p.agendaLine, p.calendarWord, p.date].map(function (b) { return b ? 1 : 0 }).join("") }
        compare(hid(2000), "0000")
        // The player adds its width and one gap to the right group.
        compare(hid(1356), "0000")
        compare(hid(1355), "1000")
        compare(hid(1300), "1000")           // music no longer fits, the rest does
        compare(hid(1100), "1000")
        compare(hid(1048), "1000")           // 324 <= 1048-724 = 324
        compare(hid(1047), "1100")           // line goes second
        compare(hid(848), "1100")
        compare(hid(847), "1110")            // then the word
        compare(hid(758), "1110")
        compare(hid(757), "1111")            // then the date
        compare(hid(0), "1111")
        // parts are cumulative and ordered
        for (var a = 0; a < 2000; a += 7) {
            var p = Logic.crowdingPlan(a, W)
            if (p.agendaLine) verify(p.music)
            if (p.calendarWord) verify(p.agendaLine)
            if (p.date) verify(p.calendarWord)
        }
        // without a player nothing is hidden for the music's sake
        var N = { left: 300, right: 700, music: 0, agendaLine: 200, calendarWord: 90, date: 80, margin: 16, gap: 8 }
        compare(Logic.crowdingPlan(1100, N).agendaLine, false)
        compare(Logic.crowdingPlan(1100, N).music, true === false)
        // junk input does not throw
        compare(Logic.crowdingPlan(NaN, null).date, false)
        compare(Logic.crowdingPlan(500, { left: "x" }).music, false)
    }
}
