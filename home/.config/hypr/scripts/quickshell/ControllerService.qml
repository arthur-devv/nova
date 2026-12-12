pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.UPower
import Quickshell.Bluetooth

// Connected game controllers, merged from UPower (battery) and BlueZ (connection).
//
// Sources, all event-driven over D-Bus — nothing here polls or spawns a process:
//  • UPower GamingInput devices mirror the kernel power_supply node a controller
//    driver creates (hid-playstation: "ps-controller-battery-<mac>"). The node
//    exists only while the controller is connected, so presence == connected.
//  • BlueZ supplies the Bluetooth link state and the user's alias, matched by MAC.
//    A connected BlueZ gamepad with no UPower entry is still listed; its battery
//    comes from BlueZ Battery1 when the device exposes it, otherwise it is unknown.
//
// Battery values are never invented: percent is -1 when no source reports one.
// UPowerDevice.percentage and BluetoothDevice.battery are both 0–1 (verified
// against a DualSense on Quickshell 0.3.2: UPower 65 % reads as 0.65).
Singleton {
    id: root

    readonly property int lowThreshold: 20
    readonly property int criticalThreshold: 10

    // Stable model for views: rows are updated in place, so a battery change does
    // not recreate delegates or replay add/remove transitions.
    readonly property ListModel model: ListModel {}
    readonly property int count: model.count

    readonly property var controllers: collect()
    onControllersChanged: sync()
    Component.onCompleted: sync()

    function macFrom(text) {
        const m = /([0-9a-f]{2}(?:[:_][0-9a-f]{2}){5})/i.exec(String(text || ""));
        return m ? m[1].replace(/_/g, ":").toUpperCase() : "";
    }
    function isGamepad(device) {
        return String(device.icon || "") === "input-gaming";
    }
    function fraction(value) {
        return Math.round(Math.max(0, Math.min(1, value)) * 100);
    }

    function collect() {
        const bluez = {};
        for (const device of Bluetooth.devices.values)
            if (device.address) bluez[device.address.toUpperCase()] = device;

        const result = [], listed = {};
        for (const device of UPower.devices.values) {
            if (device.type !== UPowerDeviceType.GamingInput || !device.ready || !device.isPresent) continue;
            const mac = macFrom(device.nativePath);
            const link = mac ? bluez[mac] : null;
            if (mac) listed[mac] = true;
            const state = device.state;
            // UPower reports 0 with an Unknown state when it has no reading at all.
            const known = Number.isFinite(device.percentage) && (device.percentage > 0 || state !== UPowerDeviceState.Unknown);
            const wireless = !!link && link.connected;
            result.push({
                key: mac || device.nativePath,
                name: (link && link.name) || device.model || "Game controller",
                transport: wireless ? "bluetooth" : (String(device.nativePath).startsWith("ps-controller") ? "usb" : "other"),
                percent: known ? fraction(device.percentage) : -1,
                charging: state === UPowerDeviceState.Charging || state === UPowerDeviceState.PendingCharge,
                full: state === UPowerDeviceState.FullyCharged
            });
        }
        for (const device of Bluetooth.devices.values) {
            const mac = String(device.address || "").toUpperCase();
            if (!device.connected || !isGamepad(device) || listed[mac]) continue;
            result.push({
                key: mac,
                name: device.name || device.deviceName || "Game controller",
                transport: "bluetooth",
                percent: device.batteryAvailable ? fraction(device.battery) : -1,
                charging: false,
                full: false
            });
        }
        return result;
    }

    function sync() {
        const wanted = {};
        for (const entry of controllers) wanted[entry.key] = entry;
        for (let i = model.count - 1; i >= 0; --i)
            if (!wanted[model.get(i).key]) model.remove(i);
        for (const entry of controllers) {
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
