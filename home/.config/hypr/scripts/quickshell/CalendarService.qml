pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root
    readonly property string folder: Quickshell.env("HOME") + "/.config/hypr/scripts/quickshell/calendar/"
    property var localEvents: []
    property var remoteEvents: []
    readonly property var events: localEvents.concat(remoteEvents)
    property bool loaded: false
    property bool stale: false
    property bool needsSignIn: false
    property string lastSuccess: ""
    property string status: "Checking optional Google calendar…"
    property string localError: ""
    readonly property bool busy: worker.running
    property double lastAttempt: 0
    property string month: ""
    property bool pending: false
    property bool saving: false
    signal saved()

    function viewMonth(day) {
        month = Qt.formatDate(day, "yyyy-MM-01")
        request({action: "list"})
    }
    function request(data) {
        if (local.running || local.input !== "") {
            if (data.action === "list") pending = true
            else queued = data
            return
        }
        if (data.action !== "list") localError = ""
        data.month = month
        local.input = JSON.stringify(data)
        local.stdinEnabled = true
        local.running = true
    }
    property var queued: null
    function mutate(data) {
        if (saving) return
        saving = true
        request(data)
    }
    property Process local: Process {
        property string input: ""
        command: ["python3", root.folder + "local_events.py"]
        onStarted: {
            write(input)
            stdinEnabled = false
        }
        stdout: StdioCollector {
            onStreamFinished: {
                const write = JSON.parse(root.local.input).action !== "list"
                try {
                    const result = JSON.parse(text)
                    if (result.error) root.localError = result.error
                    else {
                        root.localEvents = result.events
                        root.loaded = true
                        if (write) root.saved()
                    }
                } catch (e) { root.localError = "Could not read local events." }
                if (write) root.saving = false
                root.local.input = ""
                root.drain()
            }
        }
        onExited: root.drain()
    }
    function drain() {
        if (local.running || local.input !== "") return
        if (queued) {
            const data = queued
            queued = null
            request(data)
        } else if (pending) {
            pending = false
            request({action:"list"})
        }
    }
    property Timer tick: Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: root.request({action:"list"})
    }

    function accept(text) {
        try {
            const d = JSON.parse(text)
            const errors = d.errors || []
            remoteEvents = d.events || []
            stale = !!d.stale || errors.length > 0
            needsSignIn = errors.some(e => /sign-in|reconnect|expired/i.test(e))
            lastSuccess = d.last_success || ""
            status = needsSignIn ? "Reconnect Google to refresh saved events"
                : errors.includes("not configured") ? "Google Calendar is optional"
                : stale ? "Google refresh unavailable" : "Google Calendar is up to date"
        } catch (e) { status = "Google Calendar unavailable"; stale = true }
    }
    function refresh(force) {
        if (worker.running || (!force && Date.now() - lastAttempt < 60000)) return
        lastAttempt = Date.now()
        worker.command = ["python3", folder + "gcal.py", "--json"].concat(force ? ["--force"] : [])
        worker.running = true
    }
    Component.onCompleted: { viewMonth(new Date()); refresh(false) }
    property FileView cache: FileView {
        path: Quickshell.env("HOME") + "/.cache/quickshell/calendar/events.json"
        watchChanges: true
        printErrors: false
        onLoaded: root.accept(text())
        onFileChanged: reload()
    }
    property Process worker: Process {
        stdout: StdioCollector { onStreamFinished: if (text.trim()) root.accept(text) }
        onExited: code => {
            if (code !== 0) {
                root.stale = true
                root.status = "Google Calendar unavailable. Check optional dependencies."
            }
        }
    }
    property Timer timer: Timer { interval: 300000; running: true; repeat: true; onTriggered: root.refresh(false) }
}
