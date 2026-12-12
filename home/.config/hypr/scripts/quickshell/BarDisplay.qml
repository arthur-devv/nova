pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "MonitorIdentity.js" as Displays

Item {
    id: root
    // HDMI 2 is the PS5. The PC uses DisplayPort on this physical monitor.
    // Serials are machine data: ~/.config/hypr/displays.json holds
    // {"main": "<serial>", "secondary": "<serial>"} and is never committed.
    // Without it the first screen by connector name is used and PS5 input
    // detection stays off, because DDC/CI needs the main monitor's serial.
    readonly property var displayConfig: parseDisplays(displaysFile.text())
    function parseDisplays(text) {
        try { const d = JSON.parse(text || "{}"); return d && typeof d === "object" && !Array.isArray(d) ? d : ({}); }
        catch (e) { return ({}); }
    }
    readonly property string mainSerial: String(displayConfig.main || "").trim()
    readonly property string secondarySerial: String(displayConfig.secondary || "").trim()
    FileView {
        id: displaysFile
        path: (Quickshell.env("AURORA_CONFIG_ROOT") || Quickshell.env("HOME") + "/.config/hypr") + "/displays.json"
        // Load synchronously (a few bytes): displayConfig binds to text(), so the
        // first screen choice already uses the configured serials instead of
        // starting on the fallback screen and then jumping.
        preload: true
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }
    // The initial binding does not emit a change, so start the first probe here.
    Component.onCompleted: if (mainSerial !== "") inputProbe.running = true
    onMainSerialChanged: {
        root.inputSource = -1;
        root.inputAvailable = false;
        if (mainSerial !== "" && !inputProbe.running) inputProbe.running = true;
    }
    property int inputSource: -1
    property bool inputAvailable: false
    readonly property bool ps5Active: inputSource === 0x12
    readonly property var mainScreen: Displays.mainScreen(Quickshell.screens, Hyprland.monitors.values, [mainSerial, secondarySerial])
    readonly property var screen: {
        const screens = Quickshell.screens;
        const monitors = Hyprland.monitors.values;
        if (!ps5Active) return mainScreen;
        const secondary = secondarySerial === "" ? null : screens.find(s => {
            const m = monitors.find(m => m.name === s.name);
            return s.serialNumber === secondarySerial
                || (m && m.lastIpcObject && m.lastIpcObject.serial === secondarySerial);
        });
        return secondary || screens.find(s => s !== mainScreen) || mainScreen;
    }

    // This reads the input only. It never changes monitor inputs or PC focus.
    Process {
        id: inputProbe
        command: ["timeout", "8s", "ddcutil", "--sn", root.mainSerial, "getvcp", "60", "--terse"]
        // Started on completion or by onMainSerialChanged, once displays.json names a main monitor.
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                // A probe that outlived its serial (displays.json cleared) is stale.
                if (root.mainSerial === "") return;
                const match = this.text.match(/^VCP 60 SNC x([0-9a-f]+)\s*$/im);
                root.inputAvailable = match !== null;
                // Keep the last successful reading through transient DDC failures.
                if (match) {
                    const source = parseInt(match[1], 16);
                    if (source !== root.inputSource)
                        console.log("BarDisplay: main monitor input", source === 0x12 ? "PS5 / HDMI 2" : "0x" + source.toString(16));
                    root.inputSource = source;
                }
            }
        }
    }
    Timer {
        interval: 5000
        repeat: true
        running: root.mainSerial !== ""
        onTriggered: { if (!inputProbe.running) inputProbe.running = true; }
    }
    IpcHandler {
        target: "bar-display"
        function status(): string {
            return JSON.stringify({input: root.inputSource, readable: root.inputAvailable,
                ps5: root.ps5Active, screen: root.screen ? root.screen.name : ""});
        }
    }
}
