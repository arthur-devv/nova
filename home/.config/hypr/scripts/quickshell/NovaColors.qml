pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "NovaThemeLogic.js" as Logic

// Semantic colour roles (CR-007).  Ask for meaning ("textPrimary", "danger"),
// not for palette entries.  Every role is a notifiable property that updates
// within a second when the theme file, the override palette or the settings
// file change.  The algorithms live in NovaThemeLogic.js, which mirrors
// novatheme.py exactly.
Singleton {
    id: root

    // Settable: force high contrast on.  The settings file can also turn it on
    // (`interface.highContrast`); `highContrastActive` is the effective value.
    property bool highContrast: false
    readonly property bool highContrastActive: _full.highContrast

    // Input files.  Settable so tests and previews can point elsewhere.
    property string themePath: _localPath(Qt.resolvedUrl("aurora-theme.json"))
    property string overridePath: _xdgDir("XDG_CACHE_HOME", "/.cache") + "/nova/theme/palette.json"
    property string settingsPath: _xdgDir("XDG_CONFIG_HOME", "/.config") + "/nova/settings.json"

    // Only the desktop shell supplies a wallpaper. Other consumers, including
    // the lock screen, continue to resolve their own theme normally.
    property string desktopWallpaper: ""
    property bool desktopHighContrast: false
    readonly property bool onyx: Logic.isOnyx(desktopWallpaper,
        desktopHighContrast || highContrast || (_interface && _interface.highContrast))

    // Roles.
    readonly property string background: _full.roles.background
    readonly property string surface: _full.roles.surface
    readonly property string surfaceRaised: _full.roles.surfaceRaised
    readonly property string surfaceSunken: _full.roles.surfaceSunken
    readonly property string border: _full.roles.border
    readonly property string focusRing: _full.roles.focusRing
    readonly property string textPrimary: _full.roles.textPrimary
    readonly property string textSecondary: _full.roles.textSecondary
    readonly property string textMuted: _full.roles.textMuted
    readonly property string accent: _full.roles.accent
    // QML cannot declare a property named `onAccent`: the name reads as the
    // change handler of `accent`.  Use `textOnAccent` (or role("onAccent")).
    readonly property string textOnAccent: _full.roles.onAccent
    readonly property string success: _full.roles.success
    readonly property string warning: _full.roles.warning
    readonly property string danger: _full.roles.danger
    readonly property string info: _full.roles.info
    readonly property string scrim: _full.roles.scrim

    // Roles that were changed to meet a contrast threshold.
    readonly property var adjusted: _full.adjusted
    readonly property var roleNames: Logic.ROLE_NAMES

    function role(name) { return _full.roles[name] !== undefined ? _full.roles[name] : "" }
    function feature(name) { return Logic.feature(name, _theme, _full) }
    function contrastRatio(a, b) { return Logic.contrastRatio(a, b) }
    function mix(a, b, t) { return Logic.mix(a, b, t) }
    function alpha(c, a) { return Logic.alpha(c, a) }

    // ---- internals
    property var _theme: Logic.BUILTIN_THEME
    property var _override: null
    property var _interface: ({})
    property string _lastWarning: ""
    readonly property var _full: Logic.resolveFull(_theme,
        onyx ? Logic.onyxPalette(_override || _theme) : _override, _interface, highContrast)

    function _localPath(url) {
        var s = url.toString()
        return s.indexOf("file://") === 0 ? decodeURIComponent(s.slice(7)) : s
    }

    // XDG rule from CONTRACTS C1: unset, empty or relative counts as unset.
    function _xdgDir(variable, fallback) {
        var v = Quickshell.env(variable)
        if (typeof v === "string" && v.length > 0 && v.charAt(0) === "/")
            return v
        return String(Quickshell.env("HOME")) + fallback
    }

    function _warn(message) {
        if (message !== "" && message !== _lastWarning)
            console.warn("NovaColors: " + message)
        _lastWarning = message
    }

    function _refreshTheme() {
        var result = Logic.loadTheme(themeFile.content)
        _warn(result.warning)
        _theme = result.theme
    }

    function _refreshOverride() {
        var result = Logic.loadOverride(overrideFile.content)
        _warn(result.warning)
        _override = result.palette
    }

    function _refreshSettings() {
        _interface = Logic.loadInterface(settingsFile.content)
    }

    // Wrapper that keeps the last read text (null when the file is unreadable)
    // and re-reads whenever the file changes.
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
        onRefreshed: root._refreshTheme()
    }
    Source {
        id: overrideFile
        path: root.overridePath
        onRefreshed: root._refreshOverride()
    }
    Source {
        id: settingsFile
        path: root.settingsPath
        onRefreshed: root._refreshSettings()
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
            overrideFile.reload()
            settingsFile.reload()
        }
    }
}
