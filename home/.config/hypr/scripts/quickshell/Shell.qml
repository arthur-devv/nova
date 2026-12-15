import QtQuick
import Quickshell
import Quickshell.Io
// Quickshell resolves a folder's own types only when the import graph from
// this file reaches that folder. Parts and panels are loaded by path, so each
// of their folders is imported here (the qualifiers are never used).
import "applauncher" as Dir_applauncher
import "battery" as Dir_battery
import "bar" as Dir_bar
import "calendar" as Dir_calendar
import "character" as Dir_character
import "clipboard" as Dir_clipboard
import "controlcenter" as Dir_controlcenter
import "guide" as Dir_guide
import "music" as Dir_music
import "premium" as Dir_premium
import "settings" as Dir_settings
import "shell" as Dir_shell
import "volume" as Dir_volume

// Nova shell entry (CR-011 B1). Every part is created through a Loader, so a
// part that is missing or broken is logged once and the others keep running.
ShellRoot {
    id: root

    // Replaceable in tests.
    property var reloadHook: function () { Quickshell.reload(true) }
    property bool ipcEnabled: true
    property bool headless: false        // tests: no layer shell, no notification bus

    FileView {
        id: wallpaper
        onLoaded: NovaColors.desktopWallpaper = text().trim()
        onLoadFailed: NovaColors.desktopWallpaper = ""
        path: root.headless ? "" : NovaPaths.cache("theme") + "/wallpaper"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    // Prime display controls before the first panel is opened.
    Component.onCompleted: {
        if (headless) return
        NovaColors.desktopHighContrast = Qt.binding(() => UiPreferences.highContrast)
        // Respect the Appearance switch as well as the scale service's settings.
        NovaScale.reducedMotion = Qt.binding(() => UiPreferences.reducedMotion)
        BrightnessService.refresh()
    }

    readonly property alias barLoader: bar
    readonly property alias storeLoader: store
    readonly property alias hostLoader: host
    readonly property alias historyLoader: history
    readonly property alias healthLoader: health
    readonly property alias dockLoader: dock
    readonly property alias followLoader: follow
    readonly property alias mainIpc: mainHandler

    component Part: Loader {
        property string label: ""
        property bool _reported: false
        onStatusChanged: {
            if (status === Loader.Error && !_reported) {
                _reported = true
                console.warn("nova-shell: part \"" + label + "\" is not available")
            }
        }
    }

    Part { id: dock; label: "AuroraDock"; source: "AuroraDock.qml" }
    Part { id: follow; label: "WorkspaceFollow"; source: "WorkspaceFollow.qml" }
    Part { id: health; label: "BarHealth"; source: "BarHealth.qml" }
    Part { id: bar; label: "bar/Bar"; source: "bar/Bar.qml" }
    Part { id: history; label: "NotificationHistory"; source: "NotificationHistory.qml" }
    Part {
        id: store
        label: "NotificationStore"
        Component.onCompleted: setSource("shell/NotificationStore.qml",
            { ipcEnabled: root.ipcEnabled, serverEnabled: !root.headless })
    }
    // The top bar (CR-013) shows the unread state from the store.
    Binding {
        target: bar.item
        property: "notifModel"
        value: store.item ? store.item.model : null
        when: bar.item !== null
    }
    // Notification popups (CR-014), fed by the store.
    // `store` is a required property, so the popups are created only once the
    // store exists, with the store as an initial property.
    Part {
        id: popups
        label: "NotificationPopups"
        readonly property var storeItem: store.item
        function start() {
            if (!root.headless && storeItem && !item)
                setSource("shell/NotificationPopups.qml", { store: storeItem })
        }
        onStoreItemChanged: start()
        Component.onCompleted: start()
    }
    Binding {
        target: popups.item
        property: "store"
        value: store.item
        when: popups.item !== null && store.item !== null
    }
    Part {
        id: host
        label: "PanelHost"
        Component.onCompleted: setSource("shell/PanelHost.qml",
            { ipcEnabled: root.ipcEnabled, headless: root.headless })
    }

    Binding {
        target: host.item
        property: "notifModel"
        value: store.item ? store.item.model : null
        when: host.item !== null
    }
    Binding {
        target: host.item
        property: "liveNotifs"
        value: store.item ? store.item.liveNotifs : null
        when: host.item !== null
    }
    Binding {
        target: history.item
        property: "model"
        value: store.item ? store.item.model : null
        when: history.item !== null
    }

    Connections {
        target: history.item
        ignoreUnknownSignals: true
        function onExpire(uid) { if (store.item) store.item.expire(uid) }
    }

    // The bar is rebuilt from scratch when BarHealth asks for recovery.
    Connections {
        target: health.item
        ignoreUnknownSignals: true
        function onRecover() {
            bar.active = false
            bar.active = true
        }
    }

    IpcHandler {
        id: mainHandler
        objectName: "mainIpc"
        target: "main"
        enabled: root.ipcEnabled
        function forceReload(): void { root.reloadHook() }
        function ping(): string { return "ok" }
    }
}
