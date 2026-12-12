.pragma library
.import "../real/PanelRegistry.js" as Real

// Test registry: the real table, with files redirected to stub panels.
var FILES = {
    "settings": "stubs/Stub.qml",
    "volume": "stubs/StubBare.qml",
    "network": "stubs/Stub.qml",
    "bluetooth": "stubs/Stub.qml",
    "notifications": "stubs/Stub.qml",
    "clock": "stubs/Stub.qml",
    "agenda": "stubs/Stub.qml",
    "windowoverview": "stubs/Stub.qml",
    "character": "stubs/StubResizable.qml",
    "music": "stubs/StubAcceptEsc.qml",
    "tray": "stubs/DoesNotExist.qml"
}

function validName(n) { return Real.validName(n) }

function lookup(name) {
    var r = Real.lookup(name)
    if (r !== null && r.status === "ok") {
        r.entry.file = FILES[name] || "stubs/DoesNotExist.qml"
    }
    return r
}
