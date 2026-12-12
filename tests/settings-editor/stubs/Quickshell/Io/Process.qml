import QtQuick
import "../../" as Fake
// Test-only stand-in for Quickshell.Io.Process: answers from Fake.FakeBackend.
// It refuses anything but an argument list as command.
QtObject {
    id: p
    enum ExitStatus { NormalExit, CrashExit }
    property var command: []
    property var environment: ({})
    property bool stdinEnabled: false
    property bool running: false
    property var stdout: null
    signal exited(int exitCode, int exitStatus)
    property string input: ""
    function write(data) { input += data }
    property Timer timer: Timer {
        interval: Fake.FakeBackend.delay
        onTriggered: {
            var r = Fake.FakeBackend.answer(p.command, p.input)
            p.running = false
            if (p.stdout) { p.stdout.text = r.out; p.stdout.streamFinished() }
            p.exited(r.code, 0)
        }
    }
    onRunningChanged: if (running) { input = ""; timer.restart() }
}
