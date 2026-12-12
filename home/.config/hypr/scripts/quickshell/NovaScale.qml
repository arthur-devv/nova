pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "NovaThemeLogic.js" as Logic

// One scaling model for sizes and text (CR-007).
//   factor = interface.scale x density factor
//   px(n)   = round(n x factor), at least 1 for n > 0
//   font(n) = round(n x factor x textScale), never below 11
// `textScale`, `density` and `reducedMotion` are settable inputs.  Like the
// Python API, an input left at its default (1.0, "comfortable", false) lets the
// value from the settings file (`interface.*`) apply; the `...Active`
// properties hold the values actually used.
Singleton {
    id: root

    property real textScale: 1.0
    property string density: "comfortable"
    property bool reducedMotion: false

    readonly property real factor: _params.factor
    readonly property real textScaleActive: _params.textScale
    readonly property bool reducedMotionActive: _params.reducedMotion

    // Input files.  Settable so tests and previews can point elsewhere.
    property string themePath: _localPath(Qt.resolvedUrl("aurora-theme.json"))
    property string settingsPath: _xdgDir("XDG_CONFIG_HOME", "/.config") + "/nova/settings.json"

    // Each function reads `_params` / `_tokens`, so bindings that call them
    // re-evaluate when scale, preferences or the theme change.
    function px(n) { return Logic.px(_params, n) }
    function font(n) { return Logic.font(_params, n) }
    function radius(name) { return _token("radius", name) }
    function space(name) { return _token("space", name) }
    function icon(name) { return _token("icon", name) }
    function type(name) { return _token("type", name) }
    function motion(name) { return _token("motion", name) }

    // ---- internals
    property var _tokens: Logic.BUILTIN_THEME.tokens
    property var _interface: ({})
    property var _warned: ({})
    readonly property var _params: Logic.scaleParams(_interface, textScale, density, reducedMotion)

    function _token(kind, name) {
        var value = Logic.scaledToken(_params, _tokens, kind, name)
        if (value === null) {
            var key = kind + ":" + name
            if (!_warned[key]) {
                _warned[key] = true
                console.warn("NovaScale: unknown " + kind + " token: " + name)
            }
            return 0
        }
        return value
    }

    function _localPath(url) {
        var s = url.toString()
        return s.indexOf("file://") === 0 ? decodeURIComponent(s.slice(7)) : s
    }

    function _xdgDir(variable, fallback) {
        var v = Quickshell.env(variable)
        if (typeof v === "string" && v.length > 0 && v.charAt(0) === "/")
            return v
        return String(Quickshell.env("HOME")) + fallback
    }

    component Source: FileView {
        id: view
        property var content: null   // file text, or null when unreadable
        signal refreshed()
        watchChanges: true
        blockLoading: true
        printErrors: false
        property bool settled: false
        // Only report real changes, so polling does not re-resolve needlessly.
        function _update(newContent) {
            if (settled && newContent === content)
                return
            settled = true
            content = newContent
            refreshed()
        }
        onLoaded: _update(text())
        onLoadFailed: _update(null)
        onFileChanged: reload()
    }

    Source {
        id: themeFile
        path: root.themePath
        onRefreshed: {
            var result = Logic.loadTheme(content)
            if (result.warning !== "")
                console.warn("NovaScale: " + result.warning)
            root._tokens = result.theme.tokens
            root._warned = ({})
        }
    }
    Source {
        id: settingsFile
        path: root.settingsPath
        onRefreshed: root._interface = Logic.loadInterface(content)
    }

    // Safety net for file watching: creation of a file that did not exist and
    // replacement by rename are not always reported.  Re-reading three small
    // files twice a second keeps every change under the one-second limit.
    Timer {
        interval: 500
        repeat: true
        running: true
        onTriggered: {
            themeFile.reload()
            settingsFile.reload()
        }
    }
}
