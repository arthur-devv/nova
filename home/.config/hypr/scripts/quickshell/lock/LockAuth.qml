import QtQuick
import Quickshell
import Quickshell.Services.Pam
import "LockLogic.js" as Logic

// Password check state machine (B4).
//   state: "idle" | "checking" | "failed" | "unlocked"
// The authenticator is Quickshell's PamContext unless a test injects an object
// with start(), respond(text), abort() and the signals prompt(bool echo),
// finished(bool success), failed().
Scope {
    id: root

    property var authenticator: null
    property string configDirectory: _localPath(Qt.resolvedUrl("../pam"))
    property string state: "idle"
    property string status: ""
    readonly property bool busy: state === "checking"

    signal unlocked()

    readonly property string messageFailed: "Wrong password"
    readonly property string messageUnexpected: "Unlock failed — try again"

    // The password only lives here between submit() and the PAM prompt.
    property string _pending: ""
    property bool _responded: false

    readonly property var _backend: authenticator !== null ? authenticator : pam

    function submit(password) {
        if (state === "checking" || state === "unlocked")
            return
        if (typeof password !== "string" || password.length === 0)
            return
        _pending = password
        _responded = false
        state = "checking"
        status = "Checking…"
        if (_backend.start() === false)
            _giveUp()
    }

    function _localPath(url) {
        var s = url.toString()
        return s.indexOf("file://") === 0 ? decodeURIComponent(s.slice(7)) : s
    }

    function _giveUp() {
        _pending = ""
        if (state !== "checking")
            return
        state = "idle"
        status = messageUnexpected
    }

    function _onPrompt(echo) {
        if (state !== "checking")
            return
        if (echo || _responded) {
            _pending = ""
            _backend.abort()
            _giveUp()
            return
        }
        _responded = true
        var password = _pending
        _pending = ""
        _backend.respond(password)
    }

    function _onFinished(success) {
        if (state !== "checking")
            return
        _pending = ""
        if (success) {
            state = "unlocked"
            status = ""
            unlocked()
        } else {
            state = "failed"
            status = messageFailed
        }
    }

    function _onError() {
        _backend.abort()
        _giveUp()
    }

    PamContext {
        id: pam
        configDirectory: root.configDirectory
        config: "desktop-lock"
        onPamMessage: {
            if (responseRequired)
                root._onPrompt(responseVisible)
        }
        onCompleted: result => root._onFinished(result === PamResult.Success)
        onError: root._onError()
    }

    Connections {
        target: root.authenticator
        ignoreUnknownSignals: true
        function onPrompt(echo) { root._onPrompt(echo) }
        function onFinished(success) { root._onFinished(success) }
        function onFailed() { root._onError() }
    }
}
