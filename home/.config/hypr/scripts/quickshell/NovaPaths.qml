pragma Singleton

// Nova Paths for QML. Folder names are computed here (same rules as
// novapaths.py, no process per lookup). Folders are created by ONE helper
// process, `nova-paths serve`, started with the singleton and fed one request
// line per new (kind, area).
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // The CLI as installed ($HOME/.local/bin). Resolved from $HOME rather than
    // from this file's URL, which Quickshell serves from a virtual location.
    readonly property string helperPath: _absoluteEnv("HOME") + "/.local/bin/nova-paths"

    readonly property var _areaPattern: /^[a-z0-9][a-z0-9-]{0,63}$/
    property var _known: ({})     // "kind/area" -> path string
    property var _failed: ({})    // "kind/area" -> true after the helper reported an error
    property var _pending: []     // requests made before the helper was ready

    // Diagnostics (used by the tests): helper processes started, warnings issued.
    property int helperStarts: 0
    property int warningCount: 0

    function _warn(message) {
        warningCount += 1;
        console.warn("NovaPaths: " + message);
    }

    function cache(area) { return _lookup("cache", area); }
    function state(area) { return _lookup("state", area); }
    function runtime(area) { return _lookup("runtime", area); }
    function logs(area) { return _lookup("logs", area); }

    function _absoluteEnv(name) {
        const value = Quickshell.env(name);
        if (typeof value !== "string" || value === "" || value.charAt(0) !== "/")
            return "";
        return _clean(value);
    }

    // Drop empty and "." parts, keep ".." (matches novapaths._clean).
    function _clean(path) {
        return "/" + path.split("/").filter(p => p !== "" && p !== ".").join("/");
    }

    function _xdgBase(name, defaultRel) {
        const value = _absoluteEnv(name);
        if (value !== "")
            return value;
        const home = _absoluteEnv("HOME");
        return home === "" ? "" : _clean(home + "/" + defaultRel);
    }

    function _baseFor(kind) {
        if (kind === "cache") return _xdgBase("XDG_CACHE_HOME", ".cache");
        if (kind === "runtime") return _absoluteEnv("XDG_RUNTIME_DIR");
        return _xdgBase("XDG_STATE_HOME", ".local/state");
    }

    function _lookup(kind, area) {
        if (typeof area !== "string" || area === "logs" || !_areaPattern.test(area)) {
            _warn("invalid area name");
            return "";
        }
        const key = kind + "/" + area;
        const known = _known[key];
        if (known !== undefined)
            return _failed[key] === true ? "" : known;

        const base = _baseFor(kind);
        if (base === "") {
            _warn("no usable base folder for " + kind);
            return "";
        }
        const path = base + "/nova/" + (kind === "logs" ? "logs/" : "") + area;
        _known[key] = path;
        _request(kind, area);
        return path;
    }

    function _request(kind, area) {
        const line = kind + " " + area + "\n";
        if (helper.running)
            helper.write(line);
        else
            _pending.push(line);
    }

    Process {
        id: helper
        command: [root.helperPath, "serve"]
        running: root.helperPath !== "/.local/bin/nova-paths"
        stdinEnabled: true
        onStarted: root.helperStarts += 1
        onRunningChanged: {
            if (running) {
                root._pending.forEach(line => write(line));
                root._pending = [];
            }
        }
        stderr: SplitParser {
            onRead: line => {
                // "ERR <kind> <area> <message>"
                const parts = line.split(" ");
                if (parts[0] !== "ERR")
                    return;
                root._warn(line.substring(4));
                if (parts.length > 2)
                    root._failed[parts[1] + "/" + parts[2]] = true;
            }
        }
    }
}
