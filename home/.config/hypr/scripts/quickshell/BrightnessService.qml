pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Own the worker outside the popup so closing it cannot lose the final value.
Singleton {
    id: root
    property int level: 0
    property int pending: -1
    property var monitors: []
    property bool mixed: false
    property bool loaded: false
    property string error: ""
    property double updated: 0
    readonly property bool available: monitors.some(m => m.available)
    readonly property bool busy: worker.running
    readonly property bool writing: busy && worker.targetLevel >= 0

    function refresh(force = false) {
        if (busy || pending >= 0) return
        if (!force && available) {
            // Give the user first access to the DDC bus on reopening.
            if (Date.now() - updated >= 15000) reconcile.restart()
            return
        }
        reconcile.stop()
        start(-1)
    }

    function request(value) {
        reconcile.stop()
        level = Math.round(value)
        pending = level
        // Throttle instead of restarting a debounce on every pointer event.
        if (!busy && !batch.running) batch.start()
    }

    function flush() {
        if (busy || pending < 0) return
        batch.stop()
        const target = pending
        pending = -1
        start(target)
    }

    function start(target) {
        worker.targetLevel = target
        const args = ["python3", Quickshell.env("HOME") + "/.config/hypr/scripts/desktop-settings.py", "brightness-all"]
        if (target >= 0) args.push(String(target))
        worker.command = args
        worker.running = true
    }

    Timer { id: reconcile; interval: 1000; onTriggered: root.refresh(true) }
    Timer { id: batch; interval: 40; onTriggered: root.flush() }
    Process {
        id: worker
        property int targetLevel: -1
        stdout: StdioCollector {
            onStreamFinished: {
                root.loaded = true
                // Never snap back to a read or an intermediate drag position.
                if (root.pending >= 0) return
                let data
                try { data = JSON.parse(text) } catch (_) { data = {} }
                root.monitors = data.brightnessMonitors || []
                root.mixed = !!data.mixed
                root.error = data.error || (root.available ? "" : "Brightness control unavailable")
                root.level = data.brightness || 0
                root.updated = root.error ? 0 : Date.now()
            }
        }
        onExited: Qt.callLater(root.flush)
    }
}
