import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    // Only Shell.qml runs migrations; the separate lock screen only reads input.
    readonly property string targetMonitor: BarDisplay.inputSource >= 0 && BarDisplay.screen ? BarDisplay.screen.name : ""
    onTargetMonitorChanged: sync()
    function sync() {
        if (!targetMonitor || worker.running) return;
        worker.command = ["python3", Quickshell.env("HOME") + "/.config/hypr/scripts/workspace-follow.py", targetMonitor];
        worker.running = true;
    }
    Process {
        id: worker
        stdout: StdioCollector { onStreamFinished: { if (text.trim()) console.log("WorkspaceFollow:", text.trim()); } }
        stderr: StdioCollector { onStreamFinished: { if (text.trim()) console.warn(text.trim()); } }
    }
    // Reconcile after a settings reload or newly created workspace without stealing focus.
    Timer { interval: 3000; repeat: true; running: true; triggeredOnStart: true; onTriggered: root.sync() }
}
