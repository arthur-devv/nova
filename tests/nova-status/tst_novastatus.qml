// AT-12: NovaStatus against a state file and a fake control server.
// Quickshell's Io module only exists inside the quickshell binary, where Qt's
// TestCase cannot run, so this file carries a small step runner that prints
// "TEST PASS <name>" / "TEST FAIL <name>: why" and "TEST DONE".
// test_qml.py runs it as the shell of a throw-away config folder.
import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: shell

    property string dir: Quickshell.env("XDG_RUNTIME_DIR") + "/nova/status"
    property var received: []
    property bool serverUp: false
    property var audioEvents: []

    Connections {
        target: NovaStatus
        function onAudioEvent(kind) { shell.audioEvents.push(kind); }
    }

    // AT-13: a document with the four CR-009 sources.
    function fullState(seq, kind, signal) {
        return JSON.stringify({
            "schema": 1, "updated": 2.0,
            "sources": {
                "power": { "available": false, "error": null },
                "profile": { "available": false, "error": null },
                "system": { "available": false, "error": null },
                "network": { "available": true, "error": null, "state": "connected", "kind": "wifi",
                             "name": "Home", "signal": signal, "wifiEnabled": true, "airplane": false },
                "bluetooth": { "available": true, "error": null, "powered": true, "connected": 1,
                               "devices": [{ "name": "Buds", "kind": "audio-headset", "battery": 80 }] },
                "keyboard": { "available": true, "error": null, "layout": "English (US)", "short": "US",
                              "layouts": ["us", "de"] },
                "audio": { "available": true, "error": null, "volume": 42, "muted": false,
                           "micVolume": null, "micMuted": null, "sinkName": "Speakers",
                           "change": seq === 0 ? null : { "kind": kind, "seq": seq } }
            }
        });
    }

    function stateText(percent, extra) {
        return JSON.stringify({
            "schema": 1, "updated": 1.0,
            "sources": {
                "power": { "available": true, "error": null, "onAc": false, "batteries": [],
                           "combinedPercent": percent },
                "profile": { "available": true, "error": null, "active": "balanced",
                             "choices": ["power-saver", "balanced", "performance"] },
                "system": { "available": false, "error": null }
            }
        });
    }

    FileView {
        id: writer
        path: shell.dir + "/state.json"
        atomicWrites: true
        printErrors: false
    }

    SocketServer {
        id: server
        active: false
        path: shell.dir + "/control.sock"
        handler: Socket {
            parser: SplitParser {
                onRead: line => {
                    shell.received.push(line);
                    // a handler socket answers on the connection it belongs to
                }
            }
        }
    }


    property int stepIndex: -1
    property double stepStarted: 0
    property bool stepActed: false
    property int failures: 0

    function lastRequest() {
        return received.length > 0 ? JSON.parse(received[received.length - 1]) : null;
    }

    // act: run once. until: must become true within `within` ms.
    // hold: must stay true for `holdMs` ms after act (or after until).
    property var steps: [
        { name: "no service: disconnected, sources null, setProfile is quiet",
          act: () => {},
          until: () => NovaStatus.connected === false && NovaStatus.power === null
                       && NovaStatus.profile === null && NovaStatus.system === null
                       && NovaStatus.setProfile("balanced") === false,
          within: 500 },
        { name: "state file read within 1 s",
          act: () => writer.setText(stateText(61)),
          until: () => NovaStatus.power !== null && NovaStatus.power.combinedPercent === 61
                       && NovaStatus.profile.active === "balanced"
                       && NovaStatus.system.available === false,
          within: 1000 },
        { name: "rewritten state file reflected within 1 s",
          act: () => writer.setText(stateText(42)),
          until: () => NovaStatus.power.combinedPercent === 42, within: 1000 },
        { name: "malformed state file keeps the last good state",
          act: () => writer.setText("{ not json"),
          hold: () => NovaStatus.power.combinedPercent === 42, holdMs: 700 },
        { name: "truncated state file keeps the last good state",
          act: () => { const t = stateText(42); writer.setText(t.substring(0, t.length / 2)); },
          hold: () => NovaStatus.power.combinedPercent === 42, holdMs: 700 },
        { name: "wrong schema and empty file keep the last good state",
          act: () => writer.setText('{"schema":2,"sources":{}}'),
          hold: () => NovaStatus.power.combinedPercent === 42, holdMs: 700 },
        { name: "empty file keeps the last good state",
          act: () => writer.setText(""),
          hold: () => NovaStatus.power.combinedPercent === 42, holdMs: 700 },
        { name: "recovers when a good file returns",
          act: () => writer.setText(stateText(34)),
          until: () => NovaStatus.power.combinedPercent === 34, within: 1000 },
        { name: "connected becomes true when the service socket appears",
          act: () => server.active = true,
          until: () => NovaStatus.connected === true, within: 8000 },
        { name: "setProfile sends the right request",
          act: () => NovaStatus.setProfile("performance"),
          until: () => lastRequest() !== null && lastRequest().op === "set-profile"
                       && lastRequest().value === "performance"
                       && Object.keys(lastRequest()).length === 2,
          within: 2000 },
        { name: "watchSystem(true) sends one watch request, even for a second panel",
          act: () => { received = []; NovaStatus.watchSystem(true); NovaStatus.watchSystem(true); },
          until: () => received.length === 1 && lastRequest().op === "watch"
                       && lastRequest().source === "system",
          within: 2000,
          hold: () => received.length === 1, holdMs: 400 },
        { name: "releasing both watchers does not crash and reconnects",
          act: () => { NovaStatus.watchSystem(false); NovaStatus.watchSystem(false); },
          until: () => NovaStatus.connected === true, within: 8000 },
        { name: "AT-13 four sources exposed; first load (seq 3) does not fire audioEvent",
          act: () => writer.setText(fullState(3, "volume", 70)),
          until: () => NovaStatus.network !== null && NovaStatus.network.kind === "wifi"
                       && NovaStatus.network.signal === 70
                       && NovaStatus.bluetooth.connected === 1
                       && NovaStatus.bluetooth.devices[0].battery === 80
                       && NovaStatus.keyboard.short === "US" && NovaStatus.audio.volume === 42,
          within: 1500,
          hold: () => audioEvents.length === 0, holdMs: 400 },
        { name: "AT-13 audioEvent(volume) fires once when seq increases",
          act: () => writer.setText(fullState(4, "volume", 70)),
          until: () => audioEvents.length === 1 && audioEvents[0] === "volume", within: 1500,
          hold: () => audioEvents.length === 1, holdMs: 400 },
        { name: "AT-13 same seq with other changes does not fire again",
          act: () => writer.setText(fullState(4, "volume", 55)),
          until: () => NovaStatus.network.signal === 55, within: 1500,
          hold: () => audioEvents.length === 1, holdMs: 400 },
        { name: "AT-13 the new functions send the right JSON",
          act: () => {
              received = [];
              NovaStatus.setVolume("sink", 55.4);
              NovaStatus.stepVolume("source", -5);
              NovaStatus.setMute("sink", "toggle");
              NovaStatus.setMute("source", true);
              NovaStatus.setBluetoothPower(false);
              NovaStatus.setWifi(true);
          },
          until: () => {
              if (received.length !== 6) return false;
              const r = received.map(l => JSON.parse(l));
              const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
              return same(r[0], { op: "volume", target: "sink", set: 55 })
                  && same(r[1], { op: "volume", target: "source", step: -5 })
                  && same(r[2], { op: "mute", target: "sink", value: "toggle" })
                  && same(r[3], { op: "mute", target: "source", value: true })
                  && same(r[4], { op: "bluetooth-power", value: false })
                  && same(r[5], { op: "wifi", value: true });
          },
          within: 2000 }
    ]

    function report(ok, name, why) {
        if (!ok) failures += 1;
        console.log("TEST " + (ok ? "PASS " : "FAIL ") + name + (ok ? "" : ": " + why));
    }

    function finishStep(ok, why) {
        report(ok, steps[stepIndex].name, why);
        stepIndex += 1;
        stepActed = false;
        if (stepIndex >= steps.length) {
            console.log("TEST DONE failures=" + failures);
            Qt.quit();
        }
    }

    Timer {
        id: runner
        interval: 25
        running: true
        repeat: true
        property double untilDone: 0
        onTriggered: {
            if (shell.stepIndex < 0) {
                if (Date.now() - shell.stepStarted < 300) return;  // let the singleton start
                shell.stepIndex = 0;
            }
            if (shell.stepIndex >= shell.steps.length) return;
            const step = shell.steps[shell.stepIndex];
            const now = Date.now();
            if (!shell.stepActed) {
                shell.stepActed = true;
                shell.stepStarted = now;
                untilDone = 0;
                try { step.act(); } catch (e) { shell.finishStep(false, "act threw " + e); return; }
                return;
            }
            if (step.until && untilDone === 0) {
                let ok = false;
                try { ok = step.until(); } catch (e) { ok = false; }
                if (ok) {
                    untilDone = now;
                } else if (now - shell.stepStarted > step.within) {
                    shell.finishStep(false, "condition not met within " + step.within + " ms");
                    return;
                } else {
                    return;
                }
            } else if (!step.until && untilDone === 0) {
                untilDone = shell.stepStarted;
            }
            if (step.hold) {
                let ok = false;
                try { ok = step.hold(); } catch (e) { ok = false; }
                if (!ok) { shell.finishStep(false, "condition did not hold"); return; }
                if (now - untilDone < step.holdMs) return;
            }
            shell.finishStep(true, "");
        }
        Component.onCompleted: shell.stepStarted = Date.now()
    }
}
