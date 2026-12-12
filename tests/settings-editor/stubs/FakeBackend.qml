pragma Singleton
import QtQuick
// Scripted back end for the QML tests (same behaviour as stubs/fake-backend).
QtObject {
    property int delay: 15
    property string loadReply: ""
    property bool loadFail: false
    property string defaultsReply: ""
    property bool saveFail: false
    property string lastSaveInput: ""
    property var calls: []
    property bool commandWasList: true
    function reset() { delay = 15; loadFail = false; saveFail = false; lastSaveInput = ""; calls = []; commandWasList = true }
    function answer(command, input) {
        if (!Array.isArray(command)) commandWasList = false
        var verb = command[command.length - 1]
        calls = calls.concat([verb])
        if (verb === "load") return loadFail ? { code: 1, out: "" } : { code: 0, out: loadReply }
        if (verb === "defaults") return { code: 0, out: defaultsReply }
        if (verb === "save") {
            lastSaveInput = input
            if (saveFail) return { code: 1, out: JSON.stringify({ ok: false, diagnostics: [
                { level: "error", pointer: "/keyboard/layouts/0", message: "is not a layout name" }] }) }
            return { code: 0, out: JSON.stringify({ ok: true, settings: JSON.parse(input), diagnostics: [] }) }
        }
        return { code: 2, out: "" }
    }
}
