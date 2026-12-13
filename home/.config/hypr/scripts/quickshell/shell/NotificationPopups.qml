import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../"
import "NotificationPopupLogic.js" as Logic

// Notification popups (CR-014): shows new notifications from `store` as cards
// at the bottom-right of the focused monitor. Notification contents are never
// logged.
Scope {
    id: root

    required property var store
    // AuroraControl-like object: notificationsMuted, appEnabled(appName).
    property var control: AuroraControl

    // ---- test hooks
    property var clock: function () { return Date.now() }
    property var isTransient: function (live) { return live.transient === true }
    property var launcher: null            // function(argv) or null for the default
    property var screens: Quickshell.screens
    property string focusedScreenName: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    // null = the real layer-shell window (loaded on demand, needs a compositor)
    property Component windowComponent: null

    // ---- state
    readonly property alias cardModel: cards          // uid, rev, closing
    readonly property int cardCount: _countOpen()      // cards not fading out
    property real nowMs: clock()
    property string screenName: ""                    // monitor chosen when the stack opened
    property bool hovered: false
    property var inputRects: []
    property var _items: ({})
    property var _liveRefs: ({})
    property var _remaining: ({})                    // uid -> ms left, or -1
    property var _sigs: ({})
    property real _lastTick: 0

    // ---- geometry (B2)
    readonly property real cardWidth: NovaScale.px(380)
    readonly property real marginRight: NovaScale.space("medium")
    readonly property real marginBottom: NovaScale.space("medium")
    readonly property var targetScreen: Logic.pickScreen(screens, screenName)
    readonly property var windowSpec: ({
        layer: "overlay", namespace: "nova-notifications",
        keyboardFocus: "none", exclusiveZone: 0
    })

    ListModel { id: cards }

    // ---- incoming
    Connections {
        target: root.store
        function onReceived(uid) { root._onReceived(uid) }
    }
    Connections {
        target: root.store ? root.store.model : null
        function onRowsRemoved() { root._pruneMissing() }
        function onModelReset() { root._pruneMissing() }
        function onDataChanged() { root._refreshAll() }
    }

    // Watches the live notification of every card for replacement and close.
    Instantiator {
        model: cards
        delegate: Connections {
            id: watch
            required property int uid
            // Held independently of store.liveNotifs so `closed` is seen even
            // after the store has dropped its reference.
            target: root._liveRefs[uid] || null
            ignoreUnknownSignals: true
            function onSummaryChanged() { root._refresh(uid) }
            function onBodyChanged() { root._refresh(uid) }
            function onAppNameChanged() { root._refresh(uid) }
            function onAppIconChanged() { root._refresh(uid) }
            function onImageChanged() { root._refresh(uid) }
            function onActionsChanged() { root._refresh(uid) }
            function onUrgencyChanged() { root._refresh(uid) }
            function onExpireTimeoutChanged() { root._refresh(uid) }
            function onClosed() { root._removeNow(uid) }
        }
    }

    // The window exists only while there are cards.
    property var _window: null
    readonly property bool _open: cards.count > 0
    on_OpenChanged: {
        if (_window) { _window.destroy(); _window = null }
        if (!_open) return
        var comp = windowComponent || Qt.createComponent("NotificationWindow.qml")
        if (comp.status !== Component.Ready) { console.warn("NotificationPopups: window unavailable"); return }
        _window = comp.createObject(root, { popups: root })
    }

    // Only runs while cards exist (B7 performance).
    Timer {
        interval: 250
        repeat: true
        running: cards.count > 0
        onTriggered: root.tick()
    }
    Timer {
        id: fadeTimer
        interval: NovaScale.motion("exit") + 30
        onTriggered: root._finishClosing()
    }

    // ---- lookups
    function _live(uid) {
        var l = store ? store.liveNotifs : null
        return l && l[uid] ? l[uid] : null
    }

    function _row(uid) {
        var m = store ? store.model : null
        if (!m) return null
        for (var i = 0; i < m.count; i++) {
            var r = m.get(i)
            if (r.uid === uid) return r
        }
        return null
    }

    function _index(uid) {
        for (var i = 0; i < cards.count; i++)
            if (cards.get(i).uid === uid) return i
        return -1
    }

    function _countOpen() {
        var n = 0
        for (var i = 0; i < cards.count; i++)
            if (!cards.get(i).closing) n++
        return n
    }

    function openUids() {
        var out = []
        for (var i = 0; i < cards.count; i++)
            if (!cards.get(i).closing) out.unshift(cards.get(i).uid)
        return out
    }

    function cardItem(uid) { return _items[uid] || null }
    function registerCard(uid, item) { _items[uid] = item; updateInputRects() }
    function unregisterCard(uid, item) {
        if (_items[uid] === item) delete _items[uid]
        Qt.callLater(updateInputRects)
    }
    function remainingMs(uid) { return _remaining[uid] === undefined ? null : _remaining[uid] }

    // Everything a card shows, from the live notification when present, else the row.
    function snapshot(uid) {
        var row = _row(uid) || {}
        var live = _live(uid)
        var src = live || row
        var logo = NotificationApps.logo(src.appName, live && live.desktopEntry)
        var icon = Logic.pickIcon(live ? live.image : "", logo || (live && live.appIcon), row.iconPath)
        var actions = []
        if (live && live.actions) {
            for (var i = 0; i < live.actions.length; i++)
                actions.push({ id: live.actions[i].identifier, text: live.actions[i].text })
        }
        var hasDefault = false
        for (var j = 0; j < actions.length; j++)
            if (actions[j].id === "default") hasDefault = true
        var summary = String(src.summary === undefined ? "" : src.summary)
        var body = String(src.body === undefined ? "" : src.body)
        return {
            uid: uid,
            appName: String(src.appName === undefined ? (row.appName || "") : src.appName),
            summary: summary,
            body: body,
            bodyMarkup: Logic.sanitizeBody(body),
            iconKind: icon.kind,
            iconSource: icon.source,
            urgency: live ? Logic.urgencyName(live.urgency) : "normal",
            receivedAt: row.receivedAt !== undefined ? row.receivedAt : clock(),
            actions: Logic.visibleActions(actions),
            hasLive: live !== null,
            hasDefault: hasDefault
        }
    }

    function _signature(uid) {
        var s = snapshot(uid)
        var live = _live(uid)
        return JSON.stringify([s.appName, s.summary, s.body, s.iconSource, s.urgency,
                               s.actions, s.hasLive, live ? live.expireTimeout : 0])
    }

    function _timeoutFor(uid) {
        var live = _live(uid)
        return Logic.timeoutMs(live ? live.urgency : 1, live ? live.expireTimeout : 0)
    }

    // ---- showing (B1, B2)
    function _decide(uid) {
        var live = _live(uid)
        var row = _row(uid)
        if (!row || !control || (live && live.lastGeneration)) return false
        var appName = live && live.appName !== undefined ? live.appName : row.appName
        return Logic.shouldShow({
            muted: control.notificationsMuted === true,
            appEnabled: control.appEnabled(String(appName)),
            urgency: live ? live.urgency : 1,
            transient: live ? isTransient(live) : false
        })
    }

    function _onReceived(uid) {
        if (_index(uid) >= 0 && !cards.get(_index(uid)).closing) {   // replaced in place
            _restart(uid)
            return
        }
        if (!_decide(uid)) return
        // Prime the lazy window index before the first click after a shell reload.
        if (!windowComponent) WindowIndex.refresh()
        if (cards.count === 0) {
            screenName = focusedScreenName
            _lastTick = clock()
        }
        _liveRefs[uid] = _live(uid)
        cards.append({ uid: uid, rev: 0, closing: false })
        _remaining[uid] = _timeoutFor(uid)
        _sigs[uid] = _signature(uid)
        while (_countOpen() > Logic.MAX_CARDS) {
            for (var i = 0; i < cards.count; i++) {
                if (!cards.get(i).closing) { _removeNow(cards.get(i).uid); break }
            }
        }
        nowMs = clock()
    }

    function _restart(uid) {
        var i = _index(uid)
        if (i < 0) return
        _remaining[uid] = _timeoutFor(uid)
        _sigs[uid] = _signature(uid)
        cards.setProperty(i, "rev", cards.get(i).rev + 1)
    }

    // A content change restarts the timer; other row changes (e.g. read) do not.
    function _refresh(uid) {
        var i = _index(uid)
        if (i < 0 || cards.get(i).closing) return
        if (_signature(uid) !== _sigs[uid]) _restart(uid)
    }

    function _refreshAll() {
        for (var i = 0; i < cards.count; i++) _refresh(cards.get(i).uid)
    }

    function _pruneMissing() {
        for (var i = cards.count - 1; i >= 0; i--)
            if (!_row(cards.get(i).uid)) _removeNow(cards.get(i).uid)
    }

    function _removeNow(uid) {
        var i = _index(uid)
        if (i < 0) return
        cards.remove(i)
        delete _remaining[uid]
        delete _sigs[uid]
        delete _items[uid]
        delete _liveRefs[uid]
        if (cards.count === 0) hovered = false
        updateInputRects()
    }

    // Hide with a fade (B6); the row stays in the store and nothing is marked read.
    function hideCard(uid) {
        var i = _index(uid)
        if (i < 0 || cards.get(i).closing) return
        if (NovaScale.reducedMotionActive) { _removeNow(uid); return }
        cards.setProperty(i, "closing", true)
        delete _remaining[uid]
        fadeTimer.restart()
        updateInputRects()
    }

    function _finishClosing() {
        for (var i = cards.count - 1; i >= 0; i--)
            if (cards.get(i).closing) { var u = cards.get(i).uid; _removeNow(u) }
    }

    // ---- timers (B4)
    function tick() {
        var t = clock()
        var elapsed = Math.max(0, t - _lastTick)
        _lastTick = t
        nowMs = t
        if (hovered) return
        var expired = []
        for (var i = 0; i < cards.count; i++) {
            var u = cards.get(i).uid
            var r = _remaining[u]
            if (cards.get(i).closing || r === undefined || r < 0) continue
            r -= elapsed
            _remaining[u] = Math.max(0, r)
            if (r <= 0) expired.push(u)
        }
        for (var k = 0; k < expired.length; k++) hideCard(expired[k])
    }

    function setHovered(value) {
        if (value === hovered) return
        if (value) tick()
        hovered = value
        if (!value) {
            _lastTick = clock()
            for (var u in _remaining) _remaining[u] = Logic.resumeRemaining(_remaining[u])
        }
    }

    // ---- user actions (B5)
    function _navigate(command, widget, argument) {
        DesktopNavigation.navigate(command, widget, argument)
    }

    function _invoke(uid, id) {
        var live = _live(uid)
        if (!live || !live.actions) return false
        for (var i = 0; i < live.actions.length; i++) {
            if (live.actions[i].identifier === id) { live.actions[i].invoke(); return true }
        }
        return false
    }

    // The destination badge and activation always use the same live match.
    property var resolveTarget: function(name, desktopId) {
        return NotificationApps.target(name, desktopId)
    }

    function destination(uid, name) {
        var live = _live(uid)
        return resolveTarget(name, live && live.desktopEntry)
    }

    function activate(uid) {
        var snap = snapshot(uid)
        var target = destination(uid, snap.appName)
        if (target) WindowIndex.focus(target.address)
        var invoked = snap.hasLive && snap.hasDefault && _invoke(uid, "default")
        if (target || invoked) {
            _navigate("hide-notification", "", String(uid))
        } else {
            _navigate("open", "notifications", "")
        }
        hideCard(uid)
    }

    function invokeAction(uid, id) {
        if (id === "default") return
        _invoke(uid, id)
        hideCard(uid)
    }

    function closeCard(uid) {
        _navigate("dismiss-notification", "", String(uid))
        hideCard(uid)
    }

    // ---- links (section 6)
    function openLink(url) {
        if (!Logic.isLinkAllowed(url)) return
        var argv = ["xdg-open", url]
        if (launcher) launcher(argv)
        else Quickshell.execDetached(argv)
    }

    function updateInputRects() {
        var rects = []
        for (var i = 0; i < cards.count; i++) {
            var m = cards.get(i)
            var item = _items[m.uid]
            if (m.closing || !item) continue
            rects.push({ x: 0, y: item.y, width: item.width, height: item.height })
        }
        inputRects = rects
    }
}
