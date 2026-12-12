pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth

// Connected Bluetooth audio devices (earbuds, headphones, speakers) from BlueZ.
//
// Event-driven over D-Bus like ControllerService — nothing polls or spawns a process.
// A device is listed while BlueZ reports it connected with an audio-* icon class.
// Battery comes only from BlueZ Battery1 (BluetoothDevice.battery, 0–1); when the
// device does not report one, percent is -1 and no level is shown.
// `active` is true while the device's PipeWire sink (bluez_output.<MAC>) is the
// default output, read from the existing AudioService.
Singleton {
    id: root

    // Stable model for views: rows are updated in place, so a battery change does
    // not recreate delegates or replay add/remove transitions.
    readonly property ListModel model: ListModel {}
    readonly property int count: model.count

    readonly property string defaultSink: AudioService.output ? String(AudioService.output.name || "") : ""
    readonly property var devices: collect()
    onDevicesChanged: sync()
    Component.onCompleted: sync()

    function isAudio(device) {
        return String(device.icon || "").startsWith("audio-");
    }
    function iconFor(device) {
        const icon = String(device.icon || "");
        return icon === "audio-headset" || icon === "audio-headphones" ? "headphones" : "sound";
    }

    function collect() {
        const result = [];
        for (const device of Bluetooth.devices.values) {
            if (!device.connected || !isAudio(device)) continue;
            const mac = String(device.address || "").toUpperCase();
            result.push({
                key: mac || String(device.name || ""),
                name: device.name || device.deviceName || "Audio device",
                iconName: iconFor(device),
                percent: device.batteryAvailable ? Math.round(Math.max(0, Math.min(1, device.battery)) * 100) : -1,
                active: mac !== "" && defaultSink.toUpperCase().includes(mac.replace(/:/g, "_"))
            });
        }
        return result;
    }

    function sync() {
        const wanted = {};
        for (const entry of devices) wanted[entry.key] = entry;
        for (let i = model.count - 1; i >= 0; --i)
            if (!wanted[model.get(i).key]) model.remove(i);
        for (const entry of devices) {
            let index = -1;
            for (let i = 0; i < model.count; ++i)
                if (model.get(i).key === entry.key) { index = i; break; }
            if (index < 0) { model.append(entry); continue; }
            const row = model.get(index);
            for (const field in entry)
                if (row[field] !== entry[field]) model.setProperty(index, field, entry[field]);
        }
    }
}
