pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Reads the Nova Status service: state file for values, one socket for requests.
Singleton {
    id: root

    // Published sources: JS objects, or null until the first successful read.
    property var power: null
    property var profile: null
    property var system: null
    property var network: null
    property var bluetooth: null
    property var keyboard: null
    property var audio: null
    property var health: null
    // True while the control socket is connected to the service.
    readonly property bool connected: socket.connected

    // Folder of the service files; the default follows the Nova Paths layout.
    property string directory: {
        const base = Quickshell.env("XDG_RUNTIME_DIR") || "";
        return base === "" ? "" : base + "/nova/status";
    }

    property int fallbackIntervalMs: 5000   // never faster than 5 s
    property int reconnectMinMs: 5000      // retry delay, doubling up to a minute
    property int reconnectMaxMs: 60000
    property int warnIntervalMs: 60000

    // Emitted when audio.change.seq increases (never on the first load). B7 names it
    // audioChanged(kind), but a property called `audio` already owns that signal name
    // in QML (invalid override), so the signal is audioEvent(kind); see NOTES.md.
    signal audioEvent(string kind)

    property int _audioSeq: -1
    property int _systemWatchers: 0
    property double _lastWarning: 0
    property bool _hadGoodState: false
    property int _retryMs: reconnectMinMs
    property double _lastAttempt: 0

    function setVolume(target, percent) {
        const value = Math.round(Number(percent));
        if (!isFinite(value))
            return false;
        return _send({ "op": "volume", "target": String(target), "set": value });
    }

    function stepVolume(target, delta) {
        const value = Math.round(Number(delta));
        if (!isFinite(value))
            return false;
        return _send({ "op": "volume", "target": String(target), "step": value });
    }

    // value: true, false or "toggle"
    function setMute(target, value) {
        return _send({ "op": "mute", "target": String(target),
                       "value": value === "toggle" ? "toggle" : value === true });
    }

    function setBluetoothPower(on) {
        return _send({ "op": "bluetooth-power", "value": on === true });
    }

    function setWifi(on) {
        return _send({ "op": "wifi", "value": on === true });
    }

    function setProfile(name) {
        return _send({ "op": "set-profile", "value": String(name) });
    }

    // Asks the service to keep the system figures fresh while somebody shows them.
    function watchSystem(on) {
        const before = _systemWatchers;
        _systemWatchers = Math.max(0, _systemWatchers + (on ? 1 : -1));
        if (before === 0 && _systemWatchers > 0) {
            _sendWatch();
        } else if (before > 0 && _systemWatchers === 0) {
            _dropConnection();  // the service stops sampling when the watch ends
        }
    }

    // Applies state text; a malformed or partial document is ignored.
    function applyStateText(text) {
        let doc = null;
        try {
            doc = JSON.parse(text);
        } catch (e) {
            return false;
        }
        if (doc === null || typeof doc !== "object" || doc.schema !== 1
                || doc.sources === null || typeof doc.sources !== "object") {
            return false;
        }
        const s = doc.sources;
        const names = ["power", "profile", "system", "network", "bluetooth", "keyboard", "audio", "health"];
        for (const name of names) {
            const value = s[name] === undefined ? null : s[name];
            if (JSON.stringify(value) !== JSON.stringify(root[name]))
                root[name] = value;
        }
        _checkAudioChange();
        _hadGoodState = true;
        return true;
    }

    // Fires audioEvent once per increase of audio.change.seq.
    function _checkAudioChange() {
        const change = audio !== null && audio.change ? audio.change : null;
        if (change === null || typeof change.seq !== "number") {
            if (audio !== null && audio.available === true && _audioSeq < 0)
                _audioSeq = 0;  // first load without any change yet
            return;
        }
        const first = _audioSeq < 0;
        const previous = _audioSeq;
        _audioSeq = change.seq;
        if (!first && change.seq > previous)
            audioEvent(String(change.kind));
    }

    function _send(request) {
        if (!socket.connected) {
            _warn("Nova Status service is not running");
            return false;
        }
        socket.write(JSON.stringify(request) + "\n");
        socket.flush();
        return true;
    }

    function _sendWatch() {
        if (_systemWatchers > 0 && socket.connected)
            _send({ "op": "watch", "source": "system" });
    }

    function _dropConnection() {
        socket.connected = false;
        retry.interval = 200;  // reconnect quickly after a deliberate close
        retry.restart();
    }

    function _warn(message) {
        const now = Date.now();
        if (now - _lastWarning < warnIntervalMs)
            return;
        _lastWarning = now;
        console.warn("NovaStatus: " + message);
    }

    FileView {
        id: stateFile
        path: root.directory === "" ? "" : root.directory + "/state.json"
        watchChanges: true
        printErrors: false
        onFileChanged: {
            reload();
            root._tryConnect(true);  // a fresh state file means the service is alive
        }
        onLoaded: root.applyStateText(text())
        onLoadFailed: error => { /* no service yet: keep the last good state */ }
    }

    Socket {
        id: socket
        path: root.directory === "" ? "" : root.directory + "/control.sock"
        connected: true
        parser: SplitParser {
            onRead: line => { /* replies carry only ok/error: nothing to track */ }
        }
        onConnectedChanged: {
            if (connected) {
                root._retryMs = root.reconnectMinMs;
                root._sendWatch();
                stateFile.reload();
            } else {
                root._scheduleRetry();
            }
        }
        onError: error => {
            root._warn("cannot reach the Nova Status service");
            root._scheduleRetry();
        }
    }

    // Fallback when file watching misses a change.
    Timer {
        interval: root.fallbackIntervalMs
        running: true
        repeat: true
        onTriggered: stateFile.reload()
    }

    // Reconnection with back-off, so a missing service costs one attempt a minute.
    Timer {
        id: retry
        repeat: false
        onTriggered: {
            root._retryMs = Math.min(root._retryMs * 2, root.reconnectMaxMs);
            root._tryConnect();
        }
    }

    function _scheduleRetry() {
        retry.interval = _retryMs;
        retry.restart();
    }

    function _tryConnect(throttled) {
        if (socket.connected)
            return;
        const now = Date.now();
        if (throttled === true && now - _lastAttempt < fallbackIntervalMs)
            return;
        _lastAttempt = now;
        socket.connected = false;
        socket.connected = true;
    }
}
