import QtQuick
import Quickshell
import "shell"

// Panel host and store tests (AT-02..12, 18, 19, 21). Run by test_qml.py.
ShellRoot {
    id: root
    Check { id: t }

    property var screenA: ({ name: "A", width: 1920, height: 1080 })
    property var screenB: ({ name: "B", width: 1280, height: 720 })
    property var screenC: ({ name: "C", width: 800, height: 600 })

    PanelHost {
        id: host
        headless: true
        bindWindowScreen: false
        ipcEnabled: false
        screens: [root.screenA, root.screenB, root.screenC]
        focusedMonitor: ({ name: "A" })
        shellFolder: Qt.resolvedUrl("./")
    }
    NotificationStore {
        id: store
        ipcEnabled: false
        serverEnabled: false
    }

    property var received: []
    Connections { target: store; function onReceived(uid) { root.received.push(uid) } }

    function cmd(c, w, a) { DesktopNavigation.navigate(c, w, a) }
    function reset(monitor) {
        host.focusedMonitor = ({ name: monitor || "A" })
        cmd("close", "", "")
    }
    function mark(s) { console.log("MARK " + s) }
    function esc(accepted) {
        var ev = { accepted: !!accepted }
        host.escapeKey(ev)
        return ev.accepted
    }

    property var destroyedFlags: []

    function run() {
        // AT-02
        reset()
        cmd("open", "settings", "")
        t.eq("AT-02.active", DesktopNavigation.activeWidget, "settings")
        t.check("AT-02.instance", host.instance !== null)
        t.eq("AT-02.reveal", host.slot.progress, 0)
        NovaScale.reducedMotion = true
        t.eq("AT-02.finishMotion", host.slot.progress, 1)
        cmd("open", "settings", "")
        t.eq("AT-02.noMotion", host.slot.progress, 1)
        NovaScale.reducedMotion = false
        var inst = host.instance
        t.eq("AT-02.size", [inst.width, inst.height], [920, 660])
        t.check("AT-02.embedded", inst.embedded === false)
        var first = inst
        first.onGone = function () { root.destroyedFlags.push("first") }
        cmd("open", "settings", "")
        t.check("AT-02.fresh", host.instance !== first)
        reset("C")
        cmd("open", "settings", "")
        t.eq("AT-02.clamped", [host.instance.width, host.instance.height], [768, 568])

        // A content-sized corner sheet keeps its bottom edge fixed and can
        // return to the registry size without displacing the next panel.
        reset()
        cmd("open", "notifications", "")
        var bottom = host.slot.y + host.slot.height
        host.instance.preferredPanelHeight = 350
        t.eq("AT-02.sheet", [host.slot.height, host.slot.y + host.slot.height], [350, bottom])
        host.instance.preferredPanelHeight = 900
        t.eq("AT-02.maxSheet", host.slot.height, 660)
        host.instance.preferredPanelHeight = 0
        t.eq("AT-02.restoreSheet", host.slot.height, 660)

        // AT-03
        reset()
        cmd("toggle", "settings", ""); t.eq("AT-03.open", host.activeName, "settings")
        cmd("toggle", "settings", ""); t.eq("AT-03.hidden", DesktopNavigation.activeWidget, "hidden")
        cmd("toggle", "settings", "")
        cmd("toggle", "volume", "")
        t.eq("AT-03.switch", [DesktopNavigation.activeWidget, DesktopNavigation.history], ["volume", []])

        // AT-04
        reset()
        cmd("open", "settings", "")
        cmd("navigate", "network", "wifi")
        t.eq("AT-04.history", DesktopNavigation.history, [{ name: "settings", argument: "" }])
        t.eq("AT-04.mode", host.instance.initialMode, "wifi")
        t.eq("AT-04.canGoBack", DesktopNavigation.canGoBack, true)
        cmd("back", "", "")
        t.eq("AT-04.back", [DesktopNavigation.activeWidget, DesktopNavigation.history], ["settings", []])
        cmd("back", "", "")
        t.eq("AT-04.hidden", DesktopNavigation.activeWidget, "hidden")
        cmd("open", "settings", ""); cmd("navigate", "network", "wifi"); cmd("navigate", "clock", "")
        cmd("back", "", "")
        t.eq("AT-04.restoreArg", [host.activeName, host.instance.initialMode, DesktopNavigation.history.length], ["network", "wifi", 1])

        // AT-05
        reset()
        cmd("open", "bluetooth", "")
        t.eq("AT-05.fixed", host.instance.initialMode, "bt")
        cmd("open", "bluetooth", "wifi")
        t.eq("AT-05.explicit", host.instance.initialMode, "wifi")
        cmd("open", "network", "")
        t.eq("AT-05.noarg", host.instance.initialMode, "unset")
        cmd("open", "volume", "wifi")
        t.eq("AT-05.bare", host.activeName, "volume")

        // AT-06
        reset()
        host.notifModel = store.model
        host.liveNotifs = store.liveNotifs
        cmd("open", "settings", "")
        t.check("AT-06.model", host.instance.notifModel === store.model)
        t.check("AT-06.live", host.instance.liveNotifs === store.liveNotifs)
        mark("AT-06 start")
        cmd("open", "volume", "")
        mark("AT-06 end")
        t.eq("AT-06.bare", host.activeName, "volume")

        // AT-07
        reset()
        cmd("open", "settings", "")
        mark("AT-07 start")
        for (var i = 0; i < 3; i++) { cmd("open", "wallpaper", ""); cmd("open", "tray", ""); cmd("open", "nosuchpanel", "") }
        mark("AT-07 end")
        t.eq("AT-07.stays", [host.activeName, DesktopNavigation.history.length], ["settings", 0])
        cmd("navigate", "wallpaper", "")
        t.eq("AT-07.nohistory", DesktopNavigation.history, [])
        cmd("open", "volume", "")
        t.eq("AT-07.usable", host.activeName, "volume")

        // AT-08
        reset()
        cmd("open", "settings", ""); cmd("navigate", "network", "")
        cmd("close", "all", "")
        t.eq("AT-08.all", [DesktopNavigation.activeWidget, DesktopNavigation.history], ["hidden", []])
        cmd("open", "settings", ""); cmd("navigate", "network", "")
        cmd("close", "", "")
        t.eq("AT-08.empty", [DesktopNavigation.activeWidget, DesktopNavigation.history], ["hidden", []])
        cmd("open", "settings", "")
        cmd("frobnicate", "settings", "")
        t.eq("AT-08.unknown", host.activeName, "settings")

        // AT-09
        reset()
        var m = 16, bar = 46
        cmd("open", "volume", "")
        var s = host.slot
        t.eq("AT-09.corner (AT-02: bottom-right above the bar)", [s.x + s.width, s.y + s.height, s.width, s.height], [1920 - m, 1080 - bar - m, 420, 640])
        cmd("open", "settings", "")
        t.eq("AT-09.centre", [s.x, s.y], [(1920 - 920) / 2, (1080 - 660) / 2])
        cmd("open", "windowoverview", "")
        t.eq("AT-09.full", [s.x, s.y, s.width, s.height, host.instance.width], [0, 0, 1920, 1080, 1920])
        reset("C")
        cmd("open", "volume", "")
        t.eq("AT-09.cornerClamp", [s.width, s.height], [420, 600 - 2 * m - bar])

        // AT-10
        reset()
        cmd("open", "character", "")
        var c = host.instance
        t.eq("AT-10.size", [s.width, s.height], [760, 660])
        c.moveRequested(-100, 50)
        t.eq("AT-10.move", [s.x, s.y], [(1920 - 760) / 2 - 100, (1080 - 660) / 2 + 50])
        c.moveRequested(-99999, -99999)
        t.eq("AT-10.moveClamp", [s.x, s.y], [0, 0])
        c.resizeRequested(100, 40)
        t.eq("AT-10.grow", [s.width, s.height], [860, 700])
        c.resizeRequested(-5000, -5000)
        t.eq("AT-10.min", [s.width, s.height], [0.6 * 760, 0.6 * 660])
        c.resizeRequested(9000, 9000)
        t.eq("AT-10.max", [s.width, s.height], [1920 - 2 * m, 1080 - 2 * m])
        c.maximizeRequested()
        t.eq("AT-10.maximize", [s.x, s.y, s.width, s.height, c.maximized], [m, m, 1920 - 2 * m, 1080 - 2 * m, true])
        c.maximizeRequested()
        t.eq("AT-10.restore", [s.width, s.height, c.maximized], [760, 660, false])
        c.resizeRequested(50, 50)
        cmd("open", "character", "")
        t.eq("AT-10.reset", [host.slot.width, host.slot.height, host.slot.x], [760, 660, (1920 - 760) / 2])
        // A non-resizable panel has no such signals; the host never connects them.
        cmd("open", "settings", "")
        host.movePanel(10, 10); host.resizePanel(10, 10); host.toggleMaximize()
        t.eq("AT-10.nonResizable", [s.width, s.height, s.x], [920, 660, (1920 - 920) / 2])

        // AT-11
        reset()
        cmd("open", "settings", "")
        t.eq("AT-11.escape", esc(false), true)
        t.eq("AT-11.closed", DesktopNavigation.activeWidget, "hidden")
        cmd("open", "music", "")
        t.eq("AT-11.panelAccepted", esc(true), true)
        t.eq("AT-11.stillOpen", host.activeName, "music")
        var catcher = null
        function find(it) {
            if (it.objectName === "clickCatcher") { catcher = it; return }
            for (var k = 0; k < it.children.length; k++) find(it.children[k])
        }
        find(host.window.contentItem)
        t.check("AT-11.catcher", catcher !== null)
        if (catcher) {
            catcher.clicked(null)
            t.eq("AT-11.clickCloses", DesktopNavigation.activeWidget, "hidden")
        }

        // AT-12
        var u1 = store.addTestNotification({ appName: "a", summary: "one", body: "b1", iconPath: "i1", actions: [{ id: "x", text: "X" }] }, null)
        var liveCalls = []
        function fake(name) {
            return Qt.createQmlObject('import QtQuick; QtObject { signal closed(int reason); property var calls: []; function dismiss() { calls.push("dismiss") } }', root)
        }
        var l2 = fake(), l3 = fake()
        var u2 = store.addTestNotification({ summary: "two" }, l2)
        var u3 = store.addTestNotification({ summary: "three" }, l3)
        t.eq("AT-12.order", [store.model.get(0).summary, store.model.get(1).summary, store.model.get(2).summary], ["three", "two", "one"])
        var r = store.model.get(2)
        t.eq("AT-12.roles", [r.uid, r.appName, r.summary, r.body, r.iconPath, r.isRead, typeof r.receivedAt, r.actionsJson],
             [u1, "a", "one", "b1", "i1", false, "number", "[{\"id\":\"x\",\"text\":\"X\"}]"])
        t.eq("AT-12.live", Object.keys(store.liveNotifs).sort(), [String(u2), String(u3)].sort())
        cmd("hide-notification", "", String(u1))
        t.eq("AT-12.read", [store.model.get(2).isRead, store.model.count], [true, 3])
        l2.closed(1)
        t.eq("AT-12.senderClose", [Object.keys(store.liveNotifs), store.model.count], [[String(u3)], 3])
        cmd("dismiss-notification", "", String(u3))
        t.eq("AT-12.dismiss", [l3.calls, store.model.count, Object.keys(store.liveNotifs)], [["dismiss"], 2, []])
        cmd("dismiss-notification", "", "abc")
        t.eq("AT-12.badUid", store.model.count, 2)
        store.expire(u2)
        t.eq("AT-12.expire", [store.model.count, store.model.get(0).uid], [1, u1])
        var l4 = fake()
        store.addTestNotification({ summary: "four" }, l4)
        cmd("clear-notifications", "", "")
        t.eq("AT-12.clear", [store.model.count, l4.calls, Object.keys(store.liveNotifs)], [0, ["dismiss"], []])

        // AT-19
        root.received = []
        var ua = store.addTestNotification({ summary: "a" }, null)
        var ub = store.addTestNotification({ summary: "b" }, null)
        t.eq("AT-19.received", root.received, [ua, ub])
        t.eq("AT-19.count", store.notificationsIpc.count(), 2)
        store.notificationsIpc.clear()
        t.eq("AT-19.clear", [store.notificationsIpc.count(), store.model.count], [0, 0])

        // AT-18
        reset()
        var p = host.panelsIpc
        p.open("settings", "")
        t.eq("AT-18.open", p.active(), "settings")
        p.toggle("settings", "")
        t.eq("AT-18.toggleClose", p.active(), "hidden")
        p.toggle("network", "wifi")
        t.eq("AT-18.toggleOpen", [p.active(), host.instance.initialMode], ["network", "wifi"])
        p.open("settings", ""); cmd("navigate", "clock", "")
        p.back()
        t.eq("AT-18.back", [p.active(), DesktopNavigation.history], ["settings", []])
        p.close()
        t.eq("AT-18.close", [p.active(), DesktopNavigation.activeWidget], ["hidden", "hidden"])

        // AT-21
        reset()
        t.eq("AT-21.attrs", [host.windowLayer, host.windowNamespace, host.windowExclusiveZone, host.windowExclusionMode],
             ["overlay", "nova-panel", 0, "ignore"])
        t.eq("AT-21.hiddenFocus", host.windowKeyboardFocus, "none")
        cmd("open", "settings", "")
        t.eq("AT-21.openFocus", host.windowKeyboardFocus, "exclusive")
        t.eq("AT-21.screenA", host.chosenScreenName, "A")
        cmd("close", "", "")
        t.eq("AT-21.closeFocus", host.windowKeyboardFocus, "none")
        host.focusedMonitor = ({ name: "B" })
        cmd("open", "settings", "")
        t.eq("AT-21.screenB", host.chosenScreenName, "B")
        t.eq("AT-21.geometryB", [host.slot.x, host.slot.y], [(1280 - 920) / 2, (720 - 660) / 2])
        cmd("close", "", "")
        host.focusedMonitor = ({ name: "nope" })
        cmd("open", "settings", "")
        t.eq("AT-21.fallback", host.chosenScreenName, "A")
        host.focusedMonitor = null
        cmd("close", "", ""); cmd("open", "settings", "")
        t.eq("AT-21.noMonitor", host.chosenScreenName, "A")

        cmd("close", "", "")
        t.eq("AT-21.interrupted", host.slot.progress, 1)
        cmd("open", "settings", "")
        cmd("navigate", "clock", "")
        t.eq("AT-21.forward", host.slot.direction, 1)
        cmd("back", "", "")
        t.eq("AT-21.reverse", host.slot.direction, -1)
        stage2.start()
    }

    // Destruction happens on the next event-loop turn.
    Timer {
        id: stage2
        interval: 350
        onTriggered: {
            t.eq("AT-21.settled", [host.slot.progress, host.slot.opacity, host.slot.scale], [1, 1, 1])
            root.cmd("close", "", "")
            t.eq("AT-02.destroyed", root.destroyedFlags, ["first"])
            t.done()
            Qt.quit()
        }
    }
    Timer { interval: 200; running: true; onTriggered: root.run() }
}
