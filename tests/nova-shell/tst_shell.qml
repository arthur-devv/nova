import QtQuick
import Quickshell

// Shell.qml tests (AT-13, AT-20). The test shell folder holds stub parts.
ShellRoot {
    id: root
    Check { id: t }
    property var shellObj: null
    property int reloads: 0
    property var firstBar: null

    function run() {
        var comp = Qt.createComponent("Shell.qml")
        t.check("AT-13.compiles", comp.status === Component.Ready, comp.errorString())
        if (comp.status !== Component.Ready) { t.done(); Qt.quit(); return }
        shellObj = comp.createObject(root, { ipcEnabled: false, headless: true,
            reloadHook: function () { root.reloads++ } })
        var s = shellObj
        // Missing: AuroraDock, WorkspaceFollow, NotificationHistory. Present: BarHealth, bar/Bar.
        t.eq("AT-13.loaded", [s.dockLoader.item === null, s.followLoader.item === null,
             s.historyLoader.item === null, s.healthLoader.item !== null, s.barLoader.item !== null,
             s.storeLoader.item !== null, s.hostLoader.item !== null], [true, true, true, true, true, true, true])
        t.eq("AT-13.ping", s.mainIpc.ping(), "ok")
        var host = s.hostLoader.item, store = s.storeLoader.item
        t.check("AT-13.wired", host.notifModel === store.model)
        host.bindWindowScreen = false
        host.screens = [{ name: "A", width: 1920, height: 1080 }]
        DesktopNavigation.navigate("open", "settings", "")
        t.eq("AT-13.hostWorks", DesktopNavigation.activeWidget, "settings")
        t.check("AT-13.injected", host.instance.notifModel === store.model)
        DesktopNavigation.navigate("close", "", "")
        store.addTestNotification({ summary: "x" }, null)
        t.eq("AT-13.storeWorks", store.model.count, 1)

        // AT-20
        var bar = s.barLoader.item
        s.healthLoader.item.recover()
        t.check("AT-20.newBar", s.barLoader.item !== null && s.barLoader.item !== bar)
        s.mainIpc.forceReload()
        t.eq("AT-20.reload", root.reloads, 1)
        stage2.start()
    }
    Timer { id: stage2; interval: 50; onTriggered: { t.done(); Qt.quit() } }
    Timer { interval: 200; running: true; onTriggered: root.run() }
}
