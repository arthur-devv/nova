// QML-level acceptance tests (AT-03 Q, AT-07 Q, AT-08, B3 helper) for NovaPaths.
// Qt Quick Test cannot load Quickshell's built-in plugin, so this runs inside a
// headless `quickshell` instance (see run_qml_tests.py) and prints one
// "RESULT <id> PASS|FAIL <detail>" line per check, then quits.
import QtQuick
import Quickshell

ShellRoot {
    id: shell

    readonly property var kinds: ["cache", "state", "runtime", "logs"]
    readonly property var areas: ["a", "shell-bar", "x1", "0abc", "n-2"]
    readonly property var invalid: ["", "..", "a/b", "A", " a", "-a", "logs", "a b", "a.b",
        "_a", "a\n", "x".repeat(65), "é", "../x", "/a", "a/", null, undefined, 5]
    property var results: []

    function record(id, ok, detail) {
        console.log("RESULT " + id + " " + (ok ? "PASS" : "FAIL") + " " + detail);
        results.push(ok);
    }

    function at03() {
        let bad = [];
        for (const kind of kinds) {
            for (const area of invalid) {
                const before = NovaPaths.warningCount;
                const r = NovaPaths[kind](area);
                if (r !== "" || NovaPaths.warningCount !== before + 1)
                    bad.push(kind + ":" + JSON.stringify(area));
            }
        }
        record("AT-03-Q-invalid", bad.length === 0, bad.join(","));
        bad = [];
        for (const area of ["a", "x".repeat(64), "a-1"])
            for (const kind of kinds)
                if (NovaPaths[kind](area) === "") bad.push(kind + ":" + area);
        record("AT-03-Q-valid", bad.length === 0, bad.join(","));
    }

    function at07() {
        const expected = JSON.parse(Quickshell.env("NOVA_EXPECT"));
        let bad = [], n = 0;
        for (const kind of kinds)
            for (const area of areas) {
                n += 1;
                const got = NovaPaths[kind](area);
                if (got !== expected[kind + "/" + area])
                    bad.push(kind + "/" + area + " got " + got);
            }
        record("AT-07-Q", bad.length === 0 && n === 20, "n=" + n + " " + bad.join(","));
    }

    function at08() {
        const before = NovaPaths.helperStarts;
        for (let i = 0; i < 1000; i++)
            NovaPaths[kinds[i % 4]](areas[i % 5]);
        record("AT-08", NovaPaths.helperStarts === before && NovaPaths.helperStarts <= 1,
               "helperStarts=" + NovaPaths.helperStarts);
    }

    Timer {
        interval: 1500   // let the single helper process finish creating folders
        running: true
        onTriggered: {
            shell.at03();
            shell.at07();
            shell.at08();
            // Give the helper time to create the folders, then let the runner check B3.
            done.start();
        }
    }
    Timer {
        id: done
        interval: 1500
        onTriggered: {
            shell.record("AT-08-final", NovaPaths.helperStarts === 1,
                         "helperStarts=" + NovaPaths.helperStarts);
            console.log("RESULT DONE " + (shell.results.every(x => x) ? "PASS" : "FAIL"));
            Qt.quit();
        }
    }
}
