pragma Singleton
import QtQuick
import Quickshell

// Hyprland dispatches from the shell.
//
// With a Lua configuration, Hyprland 0.57 no longer accepts classic
// "dispatcher arguments" strings over IPC, so Quickshell's Hyprland.dispatch()
// fails for them. Nova's hyprctl compatibility wrapper translates classic
// dispatches to Lua, so every dispatch goes through it. Several commands are
// sent as one ordered batch.
Singleton {
    id: root

    readonly property string wrapper: _localPath(Qt.resolvedUrl("../hypr-compat/hyprctl"))

    // Top-level hyprctl commands that are not dispatchers in Hyprland 0.57.
    readonly property var _commands: ["switchxkblayout"]

    function dispatch(command) { run([command]) }

    function run(commands) {
        var list = []
        for (var i = 0; i < commands.length; i++) {
            var text = String(commands[i] || "").trim()
            if (text !== "") list.push(text)
        }
        var argv = argvFor(list)
        if (argv.length > 0) Quickshell.execDetached(argv)
    }

    // Separate from run() so tests can check the command lines.
    function argvFor(list) {
        if (list.length === 0) return []
        if (list.length === 1) {
            var words = list[0].split(/\s+/)
            return _commands.indexOf(words[0]) >= 0 ? [wrapper].concat(words)
                                                    : [wrapper, "dispatch"].concat(words)
        }
        // Batches carry dispatchers only.
        return [wrapper, "--batch", list.map(function (c) { return "dispatch " + c }).join(" ; ")]
    }

    function _localPath(u) {
        var s = String(u)
        return s.indexOf("file://") === 0 ? decodeURIComponent(s.slice(7)) : s
    }
}
