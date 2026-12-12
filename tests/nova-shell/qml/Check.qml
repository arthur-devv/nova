import QtQuick

// Minimal assertion helper: prints "RESULT <id> PASS|FAIL <detail>" lines that
// test_qml.py turns into unittest sub-tests.
QtObject {
    property int failures: 0
    function check(id, ok, detail) {
        if (!ok) failures++
        console.log("RESULT " + id + " " + (ok ? "PASS" : "FAIL") + " " + (detail || ""))
    }
    function eq(id, actual, expected, what) {
        var a = JSON.stringify(actual), e = JSON.stringify(expected)
        check(id, a === e, (what || "") + " actual=" + a + " expected=" + e)
    }
    function done() { console.log("RESULT DONE " + (failures === 0 ? "PASS" : "FAIL")) }
}
