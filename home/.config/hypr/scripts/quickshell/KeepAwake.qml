pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
QtObject {
    id: root
    property bool enabled: false
    property bool ready: false
    onEnabledChanged: if (ready) state.setText(enabled ? "on\n" : "off\n")
    // Session runtime storage preserves the user's choice across shell reloads.
    property var state: FileView {
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/quickshell/keep-awake-state"
        watchChanges: true
        onFileChanged: reload()
        preload: true
        blockLoading: true
        blockWrites: true
        printErrors: false
        onLoaded: { root.enabled = text().trim() === "on"; root.ready = true; }
        onLoadFailed: root.ready = true
        onSaveFailed: { root.ready = false; root.enabled = false; console.warn("Could not save Keep Awake state; leaving it off"); }
    }
}
