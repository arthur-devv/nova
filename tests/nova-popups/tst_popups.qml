import QtQuick
import Quickshell
import "shell"

// Q/G-level tests, run inside Quickshell (see run.sh). Prints "RESULT <id> PASS|FAIL".
ShellRoot {
    id: root

    property var tests: []
    property int index: 0
    property int failures: 0
    property var recorded: []          // DesktopNavigation commands seen
    property real t: 1000000
    property var launched: []
    property var ctx: null             // current fixture

    Connections {
        target: DesktopNavigation
        function onCommandRequested(command, widget, argument) {
            root.recorded.push({ command: command, widget: widget, argument: argument })
        }
    }

    Component { id: storeComp; NotificationStore { serverEnabled: false; ipcEnabled: false } }
    Component { id: popupsComp; NotificationPopups {} }
    Component { id: liveComp; FakeLive {} }
    Component { id: actionComp; FakeAction {} }
    Component { id: winComp; FakeWindow {} }

    // ---- helpers
    function check(cond, msg) { if (!cond) throw new Error(msg) }
    function eq(a, b, msg) { if (a !== b) throw new Error(msg + ": got " + JSON.stringify(a) + ", want " + JSON.stringify(b)) }

    function fresh(extra) {
        if (ctx) { ctx.popups.destroy(); ctx.store.destroy() }
        AuroraControl.notificationsMuted = false
        AuroraControl.disabledApps = []
        NovaScale.reducedMotion = false
        NovaScale.density = "comfortable"
        recorded = []
        launched = []
        t = 1000000
        var store = storeComp.createObject(root)
        var props = { store: store, control: AuroraControl,
                      clock: function () { return root.t },
                      isTransient: function (l) { return l.hintTransient }, launcher: function (argv) { root.launched.push(argv) },
                      screens: [{ name: "A" }, { name: "B" }], focusedScreenName: "A",
                      windowComponent: winComp }
        for (var k in (extra || {})) props[k] = extra[k]
        var popups = popupsComp.createObject(root, props)
        ctx = { store: store, popups: popups }
        return ctx
    }

    function acts(list) {
        return list.map(function (a) { return actionComp.createObject(root, { identifier: a[0], text: a[1] }) })
    }

    // Adds a notification with a fake live object.
    function notify(c, fields, liveProps) {
        var f = fields || {}
        var lp = liveProps || {}
        for (var key in { appName: 1, summary: 1, body: 1 })
            if (f[key] !== undefined && lp[key] === undefined) lp[key] = f[key]
        var live = liveComp.createObject(root, lp)
        f.appName = f.appName !== undefined ? f.appName : live.appName
        f.summary = f.summary !== undefined ? f.summary : live.summary
        f.body = f.body !== undefined ? f.body : live.body
        return { uid: c.store.addTestNotification(f, live), live: live }
    }

    function card(c, uid) { return c.popups.cardItem(uid) }

    function cmds() { return recorded.map(function (r) { return r.command }) }

    // ---- tests
    function at01() {
        var c = fresh()
        var n = notify(c, {}); eq(c.popups.openUids().length, 1, "normal shown")
        notify(c, {}, { lastGeneration: true }); eq(c.popups.openUids().length, 1, "no replay on reload")
        AuroraControl.notificationsMuted = true
        notify(c, {}); eq(c.popups.openUids().length, 1, "muted hidden")
        var cr = notify(c, {}, { urgency: 2 }); eq(c.popups.openUids().length, 2, "muted+critical shown")
        AuroraControl.disabledApps = ["Mail"]
        notify(c, {}, { urgency: 2 }); eq(c.popups.openUids().length, 2, "disabled+critical hidden")
        AuroraControl.notificationsMuted = false; AuroraControl.disabledApps = []
        notify(c, {}, { urgency: 0, hintTransient: true }); eq(c.popups.openUids().length, 2, "low+transient hidden")
        eq(c.store.model.count, 6, "all kept in the store")
    }

    function settle(done, fn) {
        later(250, function () { try { fn(); done(null) } catch (e) { done(e) } })
        return true
    }

    function at02(done) {
        var c = fresh(); var uids = []
        for (var i = 0; i < 5; i++) uids.push(notify(c, { summary: "n" + i }).uid)
        var open = c.popups.openUids()
        eq(open.length, 4, "four cards")
        eq(open[0], uids[4], "newest first"); eq(open[3], uids[1], "oldest shown")
        check(open.indexOf(uids[0]) < 0, "oldest dropped")
        eq(c.store.model.count, 5, "store keeps five")
        return settle(done, function () {
            check(card(c, uids[4]).y > card(c, uids[3]).y, "newest at bottom")
        })
    }

    function at03() {
        var c = fresh()
        var cases = [[{ expireTimeout: 10 }, 10000], [{ expireTimeout: 60 }, 30000], [{ expireTimeout: 1 }, 2000],
                     [{}, 6000], [{ urgency: 0 }, 4000], [{ urgency: 2 }, -1]]
        for (var i = 0; i < cases.length; i++) {
            var n = notify(c, {}, cases[i][0])
            eq(c.popups.remainingMs(n.uid), cases[i][1], "timeout case " + i)
        }
        // fake clock run-down: the 2 s card goes after 2 s, the 6 s card does not
        c.popups.setHovered(false)
        var a = notify(fresh(), {}, { expireTimeout: 1 })
        c = ctx
        root.t += 1900; c.popups.tick(); eq(c.popups.openUids().length, 1, "still shown at 1.9 s")
        root.t += 200; c.popups.tick(); eq(c.popups.openUids().length, 0, "hidden after 2 s")
        eq(c.store.model.count, 1, "row kept")
        eq(c.store.model.get(0).isRead, false, "not marked read")
        var k = notify(c, {}, { urgency: 2 })
        root.t += 3600000; c.popups.tick(); eq(c.popups.openUids().length, 1, "critical stays")
    }

    function at04() {
        var c = fresh(); var n = notify(c, {})
        root.t += 4000; c.popups.tick(); eq(c.popups.remainingMs(n.uid), 2000, "2 s left")
        c.popups.setHovered(true)
        root.t += 60000; c.popups.tick(); eq(c.popups.remainingMs(n.uid), 2000, "paused")
        eq(c.popups.openUids().length, 1, "still shown while hovered")
        c.popups.setHovered(false)
        check(c.popups.remainingMs(n.uid) >= 1500, "at least 1.5 s on resume")
        var m = notify(fresh(), {}); c = ctx
        root.t += 5800; c.popups.tick(); c.popups.setHovered(true); c.popups.setHovered(false)
        eq(c.popups.remainingMs(m.uid), 1500, "bumped to 1.5 s")
        root.t += 1000; c.popups.tick(); eq(c.popups.openUids().length, 1, "still there at 1 s")
        root.t += 600; c.popups.tick(); eq(c.popups.openUids().length, 0, "gone after 1.5 s")
    }

    function at05(done) {
        var c = fresh()
        var n = notify(c, { summary: "S".repeat(300), body: "line ".repeat(200) + "<b>b</b><script>x()</script><img src=\"file:///x\">" },
                       { appIcon: "mail-client" })
        var k = card(c, n.uid)
        eq(k.info.iconKind, "app", "app icon"); eq(k.info.iconSource, "image://icon/mail-client", "app icon source")
        eq(k.summaryText.maximumLineCount, 1, "summary one line"); check(k.summaryText.font.bold, "summary bold")
        eq(k.bodyText.maximumLineCount, 4, "body max lines")
        eq(k.appNameText.text.indexOf("Mail"), 0, "app name shown")
        check(k.info.bodyMarkup.indexOf("<script") < 0 && k.info.bodyMarkup.indexOf("<img") < 0, "tags stripped")
        check(k.info.bodyMarkup.indexOf("<b>b</b>") >= 0, "bold kept")
        eq(notify(c, {}, { image: "/tmp/pic.png", appIcon: "mail" }).live.image, "/tmp/pic.png", "fixture")
        var n2 = notify(c, {}, { image: "/tmp/pic.png", appIcon: "mail" })
        eq(card(c, n2.uid).info.iconKind, "app", "app logo first")
        var n3 = notify(c, {}, {}); eq(card(c, n3.uid).info.iconKind, "generic", "bell fallback")
        eq(/icons\/notifications-accent\.svg$/.test(card(c, n3.uid).iconImage.source.toString()), true, "generic source is the bundled bell")
        return settle(done, function () {
            check(k.summaryText.lineCount === 1 && k.summaryText.truncated, "summary one line, elided")
            check(k.bodyText.lineCount <= 4, "body <= 4 lines: " + k.bodyText.lineCount)
            check(k.bodyText.truncated, "body elided")
        })
    }

    function at06() {
        var c = fresh()
        var a = acts([["default", "Open"], ["reply", "Reply"]])
        var n = notify(c, {}, { actions: a })
        c.popups.activate(n.uid)
        eq(a[0].invoked, 1, "default invoked"); eq(a[1].invoked, 0, "other not invoked")
        eq(recorded.length, 1, "one command"); eq(recorded[0].command, "hide-notification", "hide cmd")
        eq(recorded[0].argument, String(n.uid), "uid")
        eq(c.store.model.get(0).isRead, true, "marked read by the store")
        eq(c.store.model.count, 1, "row kept")
        recorded = []
        var m = notify(c, {}, { actions: acts([["reply", "Reply"]]) })
        c.popups.activate(m.uid)
        eq(recorded.length, 1, "one command"); eq(recorded[0].command, "open", "open cmd")
        eq(recorded[0].widget, "notifications", "panel")
        // clicking the real card area works too
        var o = notify(c, {}, { actions: a }); recorded = []
        card(c, o.uid).cardArea.clicked(null)
        eq(recorded[0].command, "hide-notification", "mouse click path")
    }

    function at07() {
        var c = fresh()
        var a = acts([["default", "Open"], ["a", "A"], ["b", "B"], ["c", "C"], ["d", "D"]])
        var n = notify(c, {}, { actions: a })
        var k = card(c, n.uid)
        eq(k.actionButtons.count, 3, "three buttons, default hidden")
        for (var i = 0; i < k.actionButtons.count; i++) check(k.actionButtons.itemAt(i).modelData.id !== "default", "no default button")
        k.actionButtons.itemAt(1).children[1].clicked(null)
        eq(a[2].invoked, 1, "button action invoked"); eq(a[0].invoked, 0, "default untouched")
        eq(c.popups.openUids().length, 0, "card hidden")
        eq(recorded.length, 0, "no navigation for a button")
        var m = notify(c, {}, {})
        card(c, m.uid).closeArea.clicked(null)
        eq(recorded[0].command, "dismiss-notification", "close cmd"); eq(recorded[0].argument, String(m.uid), "uid")
        eq(c.store.model.count, 1, "closed row removed by store")
    }

    function at08() {
        var c = fresh()
        var a = acts([["default", "Open"], ["a", "A"]])
        var n = notify(c, {}, { actions: a })
        c.store.liveNotifs = ({})            // live object gone
        c.popups._refresh(n.uid)
        var k = card(c, n.uid)
        check(k !== null, "card stays")
        eq(k.actionButtons.count, 0, "no buttons")
        c.popups.activate(n.uid)
        eq(a[0].invoked, 0, "nothing invoked")
        eq(recorded.length, 1, "one command"); eq(recorded[0].command, "open", "panel opened")
        // a notification without a live object at all
        var uid = c.store.addTestNotification({ appName: "Mail", summary: "x" }, null)
        eq(c.popups.openUids().indexOf(uid) >= 0, true, "shown without live")
        eq(card(c, uid).actionButtons.count, 0, "no buttons without live")
    }

    function at09() {
        var c = fresh(); var n = notify(c, {})
        var at = c.store.model.get(0).receivedAt
        root.t = at + 10000; c.popups.tick(); eq(card(c, n.uid).relTime, "now", "10 s")
        root.t = at + 125000; c.popups.nowMs = root.t; eq(card(c, n.uid).relTime, "2 min", "125 s")
        root.t = at + 7200000; c.popups.nowMs = root.t; eq(card(c, n.uid).relTime, "2 h", "2 h")
    }

    function at10() {
        var c = fresh()
        NovaScale.reducedMotion = true
        var n = notify(c, {}); var k = card(c, n.uid)
        eq(k.slideAnimation.running, false, "no slide"); eq(k.fadeAnimation.running, false, "no fade")
        eq(k.x, 0, "placed at once")
        c.popups.hideCard(n.uid)
        eq(c.popups.cardModel.count, 0, "removed instantly")
        var s = c.popups.windowSpec
        eq(s.layer, "overlay", "layer"); eq(s.namespace, "nova-notifications", "namespace")
        eq(s.keyboardFocus, "none", "keyboard"); eq(s.exclusiveZone, 0, "exclusive zone")
    }

    function at11() {
        var c = fresh()
        c.popups.openLink("https://example.invalid")
        eq(launched.length, 1, "https launched"); eq(launched[0].length, 2, "argv length")
        eq(launched[0][0], "xdg-open", "xdg-open"); eq(launched[0][1], "https://example.invalid", "single url argument")
        c.popups.openLink("file:///etc/passwd"); c.popups.openLink("javascript:alert(1)")
        eq(launched.length, 1, "unsafe links ignored")
        var n = notify(c, { body: "<a href=\"https://example.invalid/p\">go</a>" })
        card(c, n.uid).bodyText.linkActivated("https://example.invalid/p")
        eq(launched.length, 2, "link signal from the card")
    }

    function at13(done) {
        var c = fresh({ focusedScreenName: "B" })
        NovaScale.density = "spacious"
        eq(c.popups.inputRects.length, 0, "no rects when empty")
        var a = notify(c, {}); var b = notify(c, {}, { actions: acts([["x", "X"]]) })
        eq(c.popups.targetScreen.name, "B", "second screen")
        var f = NovaScale.factor
        eq(c.popups.marginBottom, NovaScale.space("medium"), "bottom margin")
        eq(NovaScale.px(44), Math.round(44 * f), "44 x scale")
        eq(c.popups.marginRight, NovaScale.space("medium"), "right margin")
        eq(c.popups.cardWidth, Math.round(380 * f), "card width")
        return settle(done, function () {
        var ka = card(c, a.uid), kb = card(c, b.uid)
        eq(ka.y, 0, "first card at the top of the window"); eq(kb.width, Math.round(380 * f), "actual width")
        eq(kb.y, ka.height + NovaScale.space("small"), "stacked downward with a gap")
        var r = c.popups.inputRects
        eq(r.length, 2, "two rects")
        eq(r[0].y, ka.y, "rect 0 y"); eq(r[0].height, ka.height, "rect 0 h")
        eq(r[1].y, kb.y, "rect 1 y"); eq(r[1].width, kb.width, "rect width")
        c.popups.hideCard(a.uid); c.popups.hideCard(b.uid)
        NovaScale.reducedMotion = true
        eq(fresh().popups.inputRects.length, 0, "empty again")
        })
        // fallback to the first screen (checked in at13b)
    }

    function at13b() {
        var d = fresh({ focusedScreenName: "nowhere" }); notify(d, {})
        eq(d.popups.targetScreen.name, "A", "first screen fallback")
    }

    function at15() {
        var c = fresh()
        var n = notify(c, { summary: "old" }, { expireTimeout: 10 })
        root.t += 5000; c.popups.tick(); eq(c.popups.remainingMs(n.uid), 5000, "half gone")
        n.live.summary = "new text"
        eq(card(c, n.uid).info.summary, "new text", "text updated in place")
        eq(c.popups.remainingMs(n.uid), 10000, "timer restarted")
        eq(c.popups.openUids().length, 1, "same card")
        root.t += 1000; c.popups.tick()
        c.store.hideNotification(n.uid)           // read state alone must not restart
        eq(c.popups.remainingMs(n.uid), 9000, "read flag does not restart")
        n.live.closed(1)
        eq(c.popups.openUids().length, 0, "removed at once"); eq(c.popups.cardModel.count, 0, "gone from the model")
    }

    function at14(done) {
        var c = fresh()
        var n = notify(c, {}); var k = card(c, n.uid)
        eq(k.slideAnimation.running, true, "slide runs")
        check(k.slideAnimation.duration > 0 && k.slideAnimation.duration <= 200, "slide <= 200 ms")
        eq(k.slideAnimation.from, NovaScale.px(24), "short glide from the right")
        eq(k.slideAnimation.to, 0, "slides to 0")
        c.popups.hideCard(n.uid)
        eq(k.fadeAnimation.running, true, "fade runs"); eq(k.fadeAnimation.to, 0, "fades to 0")
        check(k.fadeAnimation.duration > 0 && k.fadeAnimation.duration <= 200, "fade <= 200 ms")
        eq(c.popups.openUids().length, 0, "not counted while fading")
        eq(c.store.model.count, 1, "row kept")
        later(400, function () {
            try { eq(c.popups.cardModel.count, 0, "removed after the fade"); done(null) } catch (e) { done(e) }
        })
        return true
    }

    function at12() {
        // Planted strings travel through every path; run.sh checks the log for them.
        var c = fresh()
        var a = acts([["default", "Open"], ["x", "X"]])
        var n = notify(c, { summary: "PLANTED-SUMMARY", body: "PLANTED-BODY <b>x</b><script>PLANTED-SCRIPT</script>" }, { actions: a })
        n.live.summary = "PLANTED-SUMMARY-2"
        c.popups.activate(n.uid)
        var m = notify(c, { summary: "PLANTED-S3", body: "PLANTED-B3" }, { urgency: 2 })
        c.popups.closeCard(m.uid)
        c.popups.openLink("https://example.invalid/PLANTED-URL")
        c.popups.openLink("javascript:PLANTED-JS")
    }

    function destinationBadge() {
        var c = fresh({resolveTarget: function() { return null }})
        var n = notify(c, {})
        var k = card(c, n.uid)
        eq(k.workspaceLabel, "", "no badge without a match")
        c.popups.resolveTarget = function() { return { workspace: 2 } }
        eq(k.workspaceLabel, "Workspace 2", "numbered workspace")
        c.popups.resolveTarget = function() { return { workspace: 4 } }
        eq(k.workspaceLabel, "4 · Design", "workspace move and custom name")
        c.popups.resolveTarget = function() { return { workspace: -99 } }
        eq(k.workspaceLabel, "", "special workspace")
    }

    // ---- runner
    function later(ms, fn) {
        var tm = Qt.createQmlObject('import QtQuick; Timer { repeat: false }', root)
        tm.interval = ms
        tm.triggered.connect(function () { fn(); tm.destroy() })
        tm.start()
    }

    function report(id, err) {
        if (err) { failures++; console.log("RESULT " + id + " FAIL " + String(err.message || err)) }
        else console.log("RESULT " + id + " PASS")
        next()
    }

    function next() {
        if (index >= tests.length) {
            console.log("SUMMARY " + (tests.length - failures) + " passed, " + failures + " failed")
            Qt.exit(failures === 0 ? 0 : 1)
            return
        }
        var test = tests[index++]
        var finished = false
        try {
            var asyncRun = test[1](function (err) { if (!finished) { finished = true; report(test[0], err) } })
            if (asyncRun !== true) { finished = true; report(test[0], null) }
        } catch (e) { finished = true; report(test[0], e) }
    }

    Component.onCompleted: {
        tests = [["destination", destinationBadge], ["AT-01", at01], ["AT-02", at02], ["AT-03", at03], ["AT-04", at04], ["AT-05", at05],
                 ["AT-06", at06], ["AT-07", at07], ["AT-08", at08], ["AT-09", at09], ["AT-10", at10],
                 ["AT-11", at11], ["AT-13", at13], ["AT-13b", at13b], ["AT-15", at15], ["AT-14", at14], ["AT-12a", at12]]
        later(100, next)
    }
}
