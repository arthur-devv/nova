import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import "lock"

// Minimal headless runner: loads each tst_*.qml (a TestCase with when:false),
// runs every test_* function and prints PASS/FAIL lines.  Quickshell's QML
// plugins exist only inside the quickshell binary, so qmltestrunner cannot be used.
ShellRoot {
    id: root
    property var files: ["t/tst_LockAuth.qml", "t/tst_LockSurface.qml", "t/tst_LockShell.qml", "t/tst_LockLogic.qml"]

    Window {
        id: win
        visible: true
        width: 800; height: 600
        Item { id: stage; anchors.fill: parent }
    }

    Timer {
        interval: 300
        running: true
        onTriggered: root.runAll()
    }

    function runAll() {
        var failures = 0, passed = 0
        for (var i = 0; i < files.length; i++) {
            var comp = Qt.createComponent(Qt.resolvedUrl(files[i]), Component.PreferSynchronous)
            if (comp.status !== Component.Ready) {
                console.log("FAIL " + files[i] + " " + comp.errorString())
                failures++
                continue
            }
            var tc = comp.createObject(stage)
            var names = []
            for (var k in tc)
                if (k.indexOf("test_") === 0) names.push(k)
            names.sort()
            for (var j = 0; j < names.length; j++) {
                var id = tc.name + "::" + names[j]
                try {
                    if (tc.init) tc.init()
                    tc[names[j]]()
                    console.log("PASS " + id)
                    passed++
                } catch (e) {
                    console.log("FAIL " + id + " " + e + " " + (e.stack || ""))
                    failures++
                }
            }
        }
        console.log("TOTAL passed=" + passed + " failed=" + failures)
        Qt.exit(failures === 0 ? 0 : 1)
    }
}
