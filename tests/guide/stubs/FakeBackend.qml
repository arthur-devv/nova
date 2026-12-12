pragma Singleton
import QtQuick

// Test control point for the stub Process.
QtObject {
    id: fb
    property var handler: null          // function(command, stdin) -> {code, out}
    property var calls: []              // [{command, stdin}]
    property bool hold: false           // when true, replies wait for release()
    property var _pending: []

    function reset() { handler = null; calls = []; hold = false; _pending = [] }
    function record(command, stdin) { calls = calls.concat([{ command: command.slice(), stdin: stdin }]) }
    function respond(command, stdin) {
        return handler ? handler(command.slice(), stdin) : { code: 1, out: "" }
    }
    function finishWhenReleased(fn) {
        if (hold) _pending.push(fn); else fn()
    }
    function release() {
        var p = _pending; _pending = []; hold = false
        p.forEach(function (fn) { fn() })
    }
    function callsTo(word) {
        return calls.filter(function (c) { return c.command.indexOf(word) >= 0 })
    }
}
