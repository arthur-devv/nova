import QtQuick
import "../.."

// Test stub for Quickshell.Io Process. Nothing is executed: when `running`
// becomes true the request goes to FakeBackend.handler(command, stdin), which
// returns {code, out}; the result is delivered asynchronously.
Item {
    id: proc
    property var command: []
    property bool running: false
    property bool stdinEnabled: false
    property var stdout: null
    property string _stdin: ""
    signal started()
    signal exited(int exitCode, int exitStatus)

    function write(data) { _stdin += data }

    onRunningChanged: if (running) { _stdin = ""; kick.restart() }

    property Timer kick: Timer {
        interval: 5
        onTriggered: {
            proc.started()
            FakeBackend.record(proc.command, proc._stdin)
            var r = FakeBackend.respond(proc.command, proc._stdin)
            FakeBackend.finishWhenReleased(function () {
                if (proc.stdout) {
                    proc.stdout.text = r.out
                    proc.stdout.streamFinished()
                }
                proc.running = false
                proc.exited(r.code, 0)
            })
        }
    }
}
