import QtQuick
import QtTest
import ".."
import "../lock"
import Quickshell

TestCase {
    id: tc
    name: "LockShell"
    when: false

    // Stand-in for WlSessionLock: one surface per entry of its screens model.
    Component {
        id: fakeLock
        QtObject {
            id: lock
            property bool locked: false
            property var content: null
            property var surfaces: []
            property var screens: ListModel { ListElement { n: "A" } ListElement { n: "B" } }
            function sync() {
                for (var i = lock.surfaces.length; i < screens.count; i++)
                    lock.surfaces.push(lock.content.createObject(null))
                lock.surfacesChanged()
            }
        }
    }
    Component {
        id: fakeAuth
        QtObject { signal prompt(bool echo); signal finished(bool success); signal failed(); function start() {} function respond(t) {} function abort() {} }
    }
    Component {
        id: shellComponent
        LockShell {}
    }

    property int exits: 0

    function make() {
        exits = 0
        var lock = createTemporaryObject(fakeLock, tc)
        var shell = createTemporaryObject(shellComponent, tc, {
            sessionLock: lock,
            displayName: "Ada Example",
            exitHook: function () { tc.exits++ }
        })
        shell.auth.authenticator = createTemporaryObject(fakeAuth, tc)
        lock.content = shell.surfaceContent
        return {lock: lock, shell: shell}
    }

    function test_AT13_lock_surfaces_unlock() {
        var t = make()
        compare(t.lock.locked, true)
        t.lock.sync()
        compare(t.lock.surfaces.length, 2)
        t.lock.screens.append({n: "C"})
        t.lock.sync()
        compare(t.lock.surfaces.length, 3)
        compare(t.lock.surfaces[2].displayName, "Ada Example")
        compare(t.lock.locked, true)
        t.shell.auth._onFinished(false)   // ignored: nothing was submitted
        compare(t.lock.locked, true)
        t.shell.auth.submit("pw")
        t.shell.auth._onFinished(true)
        compare(t.lock.locked, false)
        tryCompare(tc, "exits", 1)
    }

    function test_failure_keeps_locked() {
        var t = make()
        t.shell.auth.submit("pw")
        t.shell.auth._onFinished(false)
        t.shell.auth._onError()
        compare(t.lock.locked, true)
        compare(tc.exits, 0)
    }
}
