pragma Singleton
import QtQuick
import QtCore
import Quickshell
Singleton {
    id: root
    property string statePath: Quickshell.env("HOME") + "/.cache/quickshell/desktop-clock.ini"
    property double now: Date.now()
    property alias deadline: saved.deadline
    property alias remaining: saved.remaining
    property alias duration: saved.duration
    readonly property bool running: deadline > 0
    readonly property int secondsLeft: Math.max(0, Math.ceil((running ? deadline - now : remaining) / 1000))
    Settings {
        id: saved
        location: "file://" + root.statePath
        category: "DesktopClock"
        property double deadline: 0
        property double remaining: 300000
        property double duration: 300000
    }
    function persist() { saved.sync() }
    function preset(minutes) { deadline = 0; duration = minutes * 60000; remaining = duration; persist() }
    function toggle() {
        now = Date.now()
        if (running) { remaining = Math.max(0, deadline - now); deadline = 0 }
        else { if (remaining <= 0) remaining = duration; deadline = now + remaining }
        persist()
    }
    function reset() { deadline = 0; remaining = duration; persist() }
    function tick() {
        now = Date.now()
        if (running && now >= deadline) {
            deadline = 0; remaining = 0; persist()
            Quickshell.execDetached(["notify-send", "--app-name=Desktop timer", "Timer finished", "Your timer has finished."])
        }
    }
    Timer { interval: 1000; repeat: true; running: root.running; onTriggered: root.tick() }
}
