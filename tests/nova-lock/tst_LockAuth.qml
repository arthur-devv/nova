import QtQuick
import QtTest
import ".."
import "../lock"
import Quickshell.Services.Pam

TestCase {
    id: tc
    name: "LockAuth"
    when: false

    Component {
        id: fakeComponent
        QtObject {
            property int starts: 0
            property var responses: []
            property int aborts: 0
            property bool correct: false
            signal prompt(bool echo)
            signal finished(bool success)
            signal failed()
            function start() { starts++ }
            property bool autoFinish: true
            function respond(text) { responses.push(text); if (autoFinish) finished(text === "right") }
            function abort() { aborts++ }
        }
    }
    Component {
        id: authComponent
        LockAuth {}
    }

    property var fake
    property var auth
    SignalSpy { id: unlockedSpy }

    function init() {
        fake = createTemporaryObject(fakeComponent, tc)
        auth = createTemporaryObject(authComponent, tc, {authenticator: fake})
        unlockedSpy.target = auth
        unlockedSpy.signalName = "unlocked"
        unlockedSpy.clear()
    }

    function test_AT01_wrong_then_right() {
        auth.submit("wrong")
        compare(auth.state, "checking")
        fake.prompt(false)
        compare(auth.state, "failed")
        compare(auth.status, "Wrong password")
        auth.submit("right")
        fake.prompt(false)
        compare(auth.state, "unlocked")
        compare(unlockedSpy.count, 1)
        compare(fake.responses.length, 2)
    }

    function test_AT02_empty_and_checking_ignored() {
        auth.submit("")
        compare(fake.starts, 0)
        compare(auth.state, "idle")
        auth.submit("abc")
        auth.submit("def")
        compare(fake.starts, 1)
        compare(auth.status, "Checking…")
    }

    function test_AT03_unexpected_prompt_and_error() {
        auth.submit("abc")
        fake.prompt(true)
        compare(auth.state, "idle")
        compare(auth.status, "Unlock failed — try again")
        auth.submit("abc")
        fake.failed()
        compare(auth.state, "idle")
        compare(auth.status, "Unlock failed — try again")
        compare(unlockedSpy.count, 0)
    }

    function test_AT15_pam_flow() {
        // a fake that does not finish by itself
        var slow = createTemporaryObject(fakeComponent, tc)
        slow.autoFinish = false
        auth.authenticator = slow
        auth.submit("pw")
        slow.prompt(false)
        compare(slow.responses, ["pw"])
        slow.prompt(false)
        compare(auth.state, "idle")
        compare(auth.status, "Unlock failed — try again")
        compare(slow.aborts, 1)
        auth.submit("pw2")
        slow.prompt(true)
        compare(slow.responses, ["pw"])
        compare(auth.status, "Unlock failed — try again")
    }

    function test_pam_context_configured() {
        var real = createTemporaryObject(authComponent, tc)
        verify(real.configDirectory.endsWith("/pam"))
    }

    function test_unlock_cannot_come_from_error_paths() {
        auth.submit("x")
        fake.finished(false)
        fake.failed()
        verify(auth.state !== "unlocked")
    }
}
