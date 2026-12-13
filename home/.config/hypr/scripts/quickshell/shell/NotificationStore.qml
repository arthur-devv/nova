import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import "../"

// Receives desktop notifications and keeps them in `model` (CR-011 B8).
// Notification contents are never logged.
Scope {
    id: root

    property bool ipcEnabled: true
    property bool serverEnabled: true
    readonly property alias model: rows
    property var liveNotifs: ({})
    readonly property alias notificationsIpc: ipc
    property int _nextUid: 1

    signal received(int uid)

    ListModel { id: rows }

    function _indexOf(uid) {
        for (var i = 0; i < rows.count; i++)
            if (rows.get(i).uid === uid) return i
        return -1
    }

    function _setLive(uid, obj) {
        var m = {}
        for (var k in liveNotifs) m[k] = liveNotifs[k]
        if (obj) m[uid] = obj
        else delete m[uid]
        liveNotifs = m
    }

    // Adds a row (newest first). `live` may be null. Returns the new uid.
    function addNotification(fields, live) {
        var uid = _nextUid++
        var actions = (fields.actions || []).map(function (a) { return { id: a.id, text: a.text } })
        rows.insert(0, {
            uid: uid,
            appName: String(fields.appName || ""),
            summary: String(fields.summary || ""),
            body: String(fields.body || ""),
            iconPath: String(fields.iconPath || ""),
            isRead: false,
            receivedAt: Date.now(),
            actionsJson: JSON.stringify(actions),
            notif: live || null
        })
        if (live) {
            _setLive(uid, live)
            if (live.closed && live.closed.connect)
                live.closed.connect(function () { root._setLive(uid, null) })
        }
        received(uid)
        return uid
    }

    // Test entry point: same path as a real notification, without the bus.
    function addTestNotification(fields, live) { return addNotification(fields || {}, live || null) }

    function _fromServer(n) {
        var actions = []
        for (var i = 0; i < n.actions.length; i++)
            actions.push({ id: n.actions[i].identifier, text: n.actions[i].text })
        addNotification({
            appName: n.appName, summary: n.summary, body: n.body,
            iconPath: NotificationApps.logo(n.appName, n.desktopEntry) || n.appIcon || n.image, actions: actions
        }, n)
    }

    function _uidFrom(argument) {
        var s = String(argument)
        return /^[0-9]{1,9}$/.test(s) ? parseInt(s, 10) : -1
    }

    function _dismissLive(uid) {
        var live = liveNotifs[uid]
        if (!live) return
        _setLive(uid, null)
        if (typeof live.dismiss === "function") live.dismiss()
    }

    function dismissNotification(uid) {
        _dismissLive(uid)
        var i = _indexOf(uid)
        if (i >= 0) rows.remove(i)
    }

    function hideNotification(uid) {
        var i = _indexOf(uid)
        if (i >= 0) rows.setProperty(i, "isRead", true)
    }

    function clearNotifications() {
        var uids = Object.keys(liveNotifs)
        for (var i = 0; i < uids.length; i++) _dismissLive(parseInt(uids[i], 10))
        rows.clear()
    }

    // Called when NotificationHistory asks for a row to go.
    function expire(uid) {
        var i = _indexOf(uid)
        if (i >= 0) rows.remove(i)
    }

    function handleCommand(command, widget, argument) {
        switch (command) {
        case "dismiss-notification": { var d = _uidFrom(argument); if (d >= 0) dismissNotification(d); break }
        case "hide-notification": { var h = _uidFrom(argument); if (h >= 0) hideNotification(h); break }
        case "clear-notifications": clearNotifications(); break
        }
    }

    Connections {
        target: DesktopNavigation
        function onCommandRequested(command, widget, argument) { root.handleCommand(command, widget, argument) }
    }

    // Not created when `serverEnabled` is false (tests: no session bus).
    Loader {
        active: root.serverEnabled
        sourceComponent: NotificationServer {
            actionsSupported: true
            bodyMarkupSupported: true
            imageSupported: true
            persistenceSupported: true
            keepOnReload: true
            onNotification: n => { n.tracked = true; root._fromServer(n) }
        }
    }

    IpcHandler {
        id: ipc
        objectName: "notificationsIpc"
        target: "notifications"
        enabled: root.ipcEnabled
        function count(): int { return rows.count }
        function clear(): void { root.clearNotifications() }
    }
}
