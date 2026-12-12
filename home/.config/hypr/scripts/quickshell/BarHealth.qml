import QtQuick
import Quickshell
import Quickshell.Io

// Lives outside the bar so a missing window cannot remove its recovery handler.
Scope {
    id: root
    property int misses: 0
    property double lastRecovery: 0
    property string state: "starting"
    property string checkedScreen: ""
    property var snapshot: null
    signal recover()

    function rebuild() {
        lastRecovery = Date.now();
        misses = 0;
        state = "recovering";
        console.warn("BarHealth: rebuilding the bar on", checkedScreen);
        recover();
    }
    IpcHandler {
        target: "desktop-health"
        function recoverBar(): void { root.rebuild(); }
        function status(): string {
            return JSON.stringify({state: root.state, misses: root.misses,
                screen: root.checkedScreen, lastRecovery: root.lastRecovery});
        }
    }
    Timer {
        interval: 10000
        repeat: true
        running: true
        onTriggered: {
            if (ScreenMode.enabled) { root.misses = 0; root.state = "intentionally-hidden"; return; }
            if (monitors.running || layers.running) return;
            root.checkedScreen = BarDisplay.screen ? BarDisplay.screen.name : "";
            if (!root.checkedScreen) { root.misses = 0; root.state = "no-screen"; return; }
            root.snapshot = null;
            monitors.running = true;
        }
    }
    Process {
        id: monitors
        command: ["timeout", "3s", "hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.snapshot = JSON.parse(text); } catch (_) { root.snapshot = null; }
            }
        }
        onExited: (code, status) => {
            if (ScreenMode.enabled) { root.misses = 0; root.state = "intentionally-hidden"; return; }
            if (code !== 0 || !Array.isArray(root.snapshot)) {
                root.misses = 0; root.state = "unavailable"; return;
            }
            const monitor = root.snapshot.find(m => m.name === root.checkedScreen);
            if (!monitor || monitor.disabled || monitor.dpmsStatus === false) {
                root.misses = 0; root.state = "screen-asleep"; return;
            }
            root.snapshot = null;
            layers.running = true;
        }
    }
    Process {
        id: layers
        command: ["timeout", "3s", "hyprctl", "layers", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.snapshot = JSON.parse(text); } catch (_) { root.snapshot = null; }
            }
        }
        onExited: (code, status) => {
            if (ScreenMode.enabled) { root.misses = 0; root.state = "intentionally-hidden"; return; }
            if (code !== 0 || !root.snapshot || !root.snapshot[root.checkedScreen]
                || !BarDisplay.screen || BarDisplay.screen.name !== root.checkedScreen) {
                root.misses = 0; root.state = "unavailable"; return;
            }
            const levels = root.snapshot[root.checkedScreen].levels;
            if (!levels) { root.misses = 0; root.state = "unavailable"; return; }
            const found = Object.values(levels).some(items => items.some(layer =>
                layer.namespace === "qs-topbar" && layer.w > 0 && layer.h > 0));
            root.misses = found ? 0 : root.misses + 1;
            root.state = found ? "healthy" : "missing";
            // Three confirmed misses and a five-minute cooldown prevent reload loops.
            if (root.misses >= 3 && Date.now() - root.lastRecovery >= 300000) root.rebuild();
        }
    }
}
