import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "../"
import "PanelRegistry.js" as Registry

// Shows one panel at a time in a transparent full-monitor overlay window and
// executes the DesktopNavigation panel commands (CR-011 B3-B7, B9).
Scope {
    id: root

    // Inputs (the store's model and live map are wired by Shell.qml).
    property var notifModel: null
    property var liveNotifs: null
    property bool ipcEnabled: true
    // Replaceable in tests: screens, the focused Hyprland monitor, and the
    // shell folder the registry files are relative to.
    property var screens: Quickshell.screens
    property var focusedMonitor: Hyprland.focusedMonitor
    property bool bindWindowScreen: true
    // Empty means "relative to this file": Quickshell serves the shell from
    // its own qs:@ scheme, and a component created from a file:// URL loses
    // the shell's singletons. Tests point it at a staged folder instead.
    property string shellFolder: ""

    // State.
    readonly property bool open: _current !== null
    readonly property string activeName: _current ? _current.name : "hidden"
    property var _current: null          // {name, argument} or null
    property var _history: []
    property var _screen: null           // screen chosen when the panel opened
    property var _warned: ({})
    property var _components: ({})
    property var _instance: null
    property var _entry: null
    // Geometry (physical-to-logical px) of the slot; manual* when resized.
    property var _manual: null           // {x, y, w, h} or null
    property bool _maximized: false

    // Window attributes (B12). The real window and the headless stand-in are
    // both configured from these values.
    property bool headless: false        // tests: plain Window instead of layer shell
    readonly property string windowLayer: "overlay"
    readonly property string windowNamespace: "nova-panel"
    readonly property string windowKeyboardFocus: open ? "exclusive" : "none"
    readonly property int windowExclusiveZone: 0
    readonly property string windowExclusionMode: "ignore"
    readonly property var chosenScreen: _screen
    readonly property string chosenScreenName: _screen ? _screen.name : ""
    property Item slot: null
    property var window: null
    readonly property alias panelsIpc: panelsHandler
    readonly property var instance: _instance

    readonly property real monitorWidth: _screen ? _screen.width : 0
    readonly property real monitorHeight: _screen ? _screen.height : 0
    readonly property real margin: NovaScale.space("spaceMedium")
    readonly property real barHeight: NovaScale.px(46)

    // ---- commands
    function handleCommand(command, widget, argument) {
        widget = widget || ""
        argument = argument || ""
        switch (command) {
        case "navigate": _navigate(widget, argument, false); break
        case "open": _navigate(widget, argument, true); break
        case "toggle":
            if (_current && _current.name === widget) _closePanel()
            else _navigate(widget, argument, true)
            break
        case "back": _back(); break
        case "close": _closePanel(); break
        default:
            // Commands of other parts (notifications, ...) are not ours.
            break
        }
    }

    function _log(key, text) {
        if (_warned[key]) return
        var w = _warned
        w[key] = true
        _warned = w
        console.warn("nova-shell: " + text)
    }

    function _validArgument(argument) {
        return typeof argument === "string" && argument.length <= 256
            && !/[\u0000-\u001f\u007f]/.test(argument)
    }

    // Resolves a name to a loaded Component, or null (logged once).
    function _resolve(name) {
        var found = Registry.lookup(name)
        if (found === null) {
            _log("unknown:" + String(name).slice(0, 40), "unknown panel name")
            return null
        }
        if (found.status !== "ok") {
            _log("missing:" + name, "panel \"" + name + "\" is not installed")
            return null
        }
        var comp = _components[found.entry.file]
        if (!comp) {
            comp = Qt.createComponent((shellFolder === "" ? "../" : shellFolder.toString().replace(/\/+$/, "") + "/") + found.entry.file,
                                      Component.PreventCache)
            var c = _components
            c[found.entry.file] = comp
            _components = c
        }
        if (comp.status !== Component.Ready) {
            _log("missing:" + name, "panel \"" + name + "\" is not installed")
            return null
        }
        return { entry: found.entry, component: comp }
    }

    function _navigate(name, argument, clearHistory) {
        if (!_validArgument(argument)) {
            _log("badarg", "panel argument rejected")
            return
        }
        var res = _resolve(name)
        if (res === null) return
        var hist = clearHistory ? [] : _history.slice()
        if (!clearHistory && _current)
            hist.push({ name: _current.name, argument: _current.argument })
        _show(name, argument, res, !clearHistory && _current ? 1 : 0)
        _history = hist
        DesktopNavigation.history = hist
    }

    function _back() {
        if (_history.length === 0) { _closePanel(); return }
        var hist = _history.slice()
        // Skip entries that can no longer be shown.
        while (hist.length > 0) {
            var prev = hist.pop()
            var res = _resolve(prev.name)
            if (res !== null) {
                _show(prev.name, prev.argument, res, -1)
                _history = hist
                DesktopNavigation.history = hist
                return
            }
        }
        _closePanel()
    }

    function _closePanel() {
        if (slot) slot.settle()
        _destroyInstance()
        _current = null
        _entry = null
        _history = []
        DesktopNavigation.history = []
        DesktopNavigation.activeWidget = "hidden"
    }

    function _destroyInstance() {
        var old = _instance
        _instance = null
        if (old) {
            old.visible = false
            old.destroy()
        }
    }

    function _show(name, argument, res, direction) {
        if (!_current) _pickScreen()
        _destroyInstance()
        _manual = null
        _maximized = false
        _entry = res.entry
        _current = { name: name, argument: argument }
        DesktopNavigation.activeWidget = name
        _instance = _createPanel(res, argument)
        if (_instance) {
            slot.reveal(direction)
            _instance.forceActiveFocus()
        }
    }

    function _has(obj, prop) {
        return prop in obj
    }

    function _createPanel(res, argument) {
        var obj = res.component.createObject(slot)
        if (!obj) {
            _log("create:" + _current.name, "panel \"" + _current.name + "\" is not installed")
            return null
        }
        obj.width = Qt.binding(function () { return slot.width })
        obj.height = Qt.binding(function () { return slot.height })
        if (_has(obj, "notifModel")) obj.notifModel = notifModel
        if (_has(obj, "liveNotifs")) obj.liveNotifs = liveNotifs
        if (_has(obj, "embedded")) obj.embedded = false
        var prop = res.entry.argumentProperty
        var value = argument !== "" ? argument : (res.entry.fixedArgument || "")
        if (prop && value !== "" && _has(obj, prop)) obj[prop] = value
        if (res.entry.resizable) {
            if (_has(obj, "moveRequested")) obj.moveRequested.connect(movePanel)
            if (_has(obj, "resizeRequested")) obj.resizeRequested.connect(resizePanel)
            if (_has(obj, "maximizeRequested")) obj.maximizeRequested.connect(toggleMaximize)
        }
        return obj
    }

    // ---- screen choice
    function _pickScreen() {
        var list = screens || []
        var wanted = focusedMonitor ? focusedMonitor.name : ""
        var pick = null
        for (var i = 0; i < list.length; i++)
            if (wanted !== "" && list[i].name === wanted) { pick = list[i]; break }
        _screen = pick || (list.length > 0 ? list[0] : null)
    }

    // ---- geometry
    readonly property real _maxW: Math.max(1, monitorWidth - 2 * margin)
    readonly property real _maxH: Math.max(1, monitorHeight - 2 * margin)

    function _scaledSize() {
        if (!_entry) return { w: 0, h: 0 }
        if (_entry.placement === "full") return { w: monitorWidth, h: monitorHeight }
        var availH = _entry.placement === "corner" ? _maxH - barHeight : _maxH
        // A content-sized sheet can request less space within its registry slot.
        var preferred = _instance && _has(_instance, "preferredPanelHeight") ? _instance.preferredPanelHeight : 0
        return {
            w: Math.min(NovaScale.px(_entry.width), _maxW),
            h: Math.min(NovaScale.px(_entry.height), availH, preferred > 0 ? preferred : availH)
        }
    }

    function _defaultRect() {
        var s = _scaledSize()
        if (!_entry) return { x: 0, y: 0, w: 0, h: 0 }
        switch (_entry.placement) {
        case "full": return { x: 0, y: 0, w: s.w, h: s.h }
        case "corner": return { x: monitorWidth - margin - s.w, y: monitorHeight - barHeight - margin - s.h, w: s.w, h: s.h }
        default: return { x: (monitorWidth - s.w) / 2, y: (monitorHeight - s.h) / 2, w: s.w, h: s.h }
        }
    }

    readonly property var rect: _manual ? _manual : _defaultRect()

    function _currentRect() {
        var r = rect
        return { x: r.x, y: r.y, w: r.w, h: r.h }
    }

    function movePanel(dx, dy) {
        if (!_entry || !_entry.resizable) return
        var r = _currentRect()
        r.x = Math.max(0, Math.min(monitorWidth - r.w, r.x + dx))
        r.y = Math.max(0, Math.min(monitorHeight - r.h, r.y + dy))
        _manual = r
    }

    function resizePanel(dx, dy) {
        if (!_entry || !_entry.resizable || _maximized) return
        var r = _currentRect()
        var minW = 0.6 * NovaScale.px(_entry.width)
        var minH = 0.6 * NovaScale.px(_entry.height)
        r.w = Math.max(minW, Math.min(_maxW, r.w + dx))
        r.h = Math.max(minH, Math.min(_maxH, r.h + dy))
        r.x = Math.max(0, Math.min(monitorWidth - r.w, r.x))
        r.y = Math.max(0, Math.min(monitorHeight - r.h, r.y))
        _manual = r
    }

    function toggleMaximize() {
        if (!_entry || !_entry.resizable) return
        _maximized = !_maximized
        _manual = _maximized ? { x: margin, y: margin, w: _maxW, h: _maxH } : null
        if (_instance && _has(_instance, "maximized")) _instance.maximized = _maximized
    }

    // ---- key handling (also used by tests)
    function escapePressed() { _closePanel() }

    // ---- window
    function escapeKey(event) {
        if (event.accepted) return
        event.accepted = true
        escapePressed()
    }

    // Panel area: transparent click catcher plus the slot for the panel.
    Component {
        id: content
        Item {
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: event => root.escapeKey(event)
            Component.onCompleted: root.slot = slotItem
            Component.onDestruction: if (root.slot === slotItem) root.slot = null

            MouseArea {
                objectName: "clickCatcher"
                anchors.fill: parent
                onClicked: root._closePanel()
            }
            Item {
                id: slotItem
                objectName: "panelSlot"
                x: root.rect.x
                y: root.rect.y
                width: root.rect.w
                height: root.rect.h

                // Animate the rendered slot, leaving panel sizing and focus synchronous.
                property real progress: 1
                property int direction: 0
                readonly property bool corner: !!root._entry && root._entry.placement === "corner"
                readonly property bool full: !!root._entry && root._entry.placement === "full"
                function settle() {
                    enter.stop()
                    progress = 1
                }
                function reveal(step) {
                    settle()
                    // The command centre already owns its entrance.
                    if (root.activeName === "applauncher" || !enter.duration) return
                    direction = step
                    progress = 0
                    enter.start()
                }
                opacity: 0.25 + 0.75 * progress
                layer.enabled: enter.running && !full
                transformOrigin: corner ? Item.BottomRight : Item.Center
                scale: full || direction ? 1 : 1 - (1 - progress) * (corner ? 0.025 : 0.016)
                transform: Translate {
                    x: slotItem.direction * NovaScale.px(16) * (1 - slotItem.progress)
                    y: slotItem.direction || slotItem.full ? 0 :
                       NovaScale.px(slotItem.corner ? 14 : 8) * (1 - slotItem.progress)
                }
                NumberAnimation {
                    id: enter
                    target: slotItem
                    property: "progress"
                    to: 1
                    duration: NovaScale.motion(slotItem.direction ? "fast" : "panel")
                    easing.type: Easing.OutCubic
                }
                Connections {
                    target: NovaScale
                    function onReducedMotionActiveChanged() {
                        if (NovaScale.reducedMotionActive) slotItem.settle()
                    }
                }
            }
        }
    }

    Component {
        id: layerWindow
        Loader {
            source: "PanelLayerWindow.qml"
            onLoaded: { item.host = root; item.content = content; root.window = item }
        }
    }

    // Test stand-in: an ordinary window of the monitor's size (no layer shell).
    Component {
        id: plainWindow
        Window {
            visible: root.open
            color: "transparent"
            width: Math.max(1, root.monitorWidth)
            height: Math.max(1, root.monitorHeight)
            Component.onCompleted: root.window = this
            Loader { anchors.fill: parent; sourceComponent: content }
        }
    }

    Loader {
        id: windowLoader
        sourceComponent: root.headless ? plainWindow : layerWindow
    }

    Connections {
        target: DesktopNavigation
        function onCommandRequested(command, widget, argument) {
            root.handleCommand(command, widget, argument)
        }
    }

    IpcHandler {
        id: panelsHandler
        objectName: "panelsIpc"
        target: "panels"
        enabled: root.ipcEnabled
        function open(name: string, argument: string): void { root.handleCommand("open", name, argument) }
        function close(): void { root.handleCommand("close", "", "") }
        function toggle(name: string, argument: string): void { root.handleCommand("toggle", name, argument) }
        function back(): void { root.handleCommand("back", "", "") }
        function active(): string { return root.activeName }
    }
}
