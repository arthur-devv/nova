import QtQuick
import QtTest
import ".."
import "../lock"

TestCase {
    id: tc
    name: "LockSurface"
    when: false

    Component {
        id: fakeComponent
        QtObject {
            property var responses: []
            signal prompt(bool echo)
            signal finished(bool success)
            signal failed()
            function start() { Qt.callLater(prompt, false) }
            function respond(text) { responses.push(text); finished(text === "right") }
            function abort() {}
        }
    }
    Component { id: authComponent; LockAuth {} }
    Component { id: surfaceComponent; LockSurface { width: 400; height: 300 } }

    function make(props) {
        var fake = createTemporaryObject(fakeComponent, tc)
        var auth = createTemporaryObject(authComponent, tc, {authenticator: fake})
        props = props || {}
        props.auth = auth
        if (props.wallpaperPointer === undefined)
            props.wallpaperPointer = "/nonexistent/wallpaper"
        var s = createTemporaryObject(surfaceComponent, tc.parent, props)
        return {fake: fake, auth: auth, surface: s}
    }

    function pointer(name) { return Qt.resolvedUrl(name).toString().replace("file://", "") }

    function find(item, name) {
        for (var i = 0; i < item.children.length; i++) {
            var c = item.children[i]
            if (c.objectName === name) return c
            var r = find(c, name)
            if (r) return r
        }
        return null
    }

    function submit(t, text) {
        t.surface.field.text = text
        t.surface.field.accepted()
    }

    function test_AT05_content() {
        var t = make({displayName: "Ada Example", now: new Date(2026, 11, 11, 14, 32)})
        compare(t.surface.timeText, "14:32")
        compare(find(t.surface, "time").text, "14:32")
        verify(find(t.surface, "date").text.indexOf("11") >= 0)
        compare(find(t.surface, "name").text, "Ada Example")
        verify(!t.surface.hasWallpaper)
    }

    function test_AT05_wallpaper() {
        var t = make({wallpaperPointer: pointer("pointer-ok.txt")})
        verify(t.surface.wallpaperPath.length > 0)
        tryVerify(function () { return t.surface.hasWallpaper })
        verify(!make({}).surface.hasWallpaper)
        verify(!make({wallpaperPointer: pointer("pointer-missing.txt")}).surface.hasWallpaper)
        verify(!make({wallpaperPointer: pointer("pointer-gone.txt")}).surface.hasWallpaper)
        var bad = make({wallpaperPointer: pointer("pointer-bad.txt")})
        compare(bad.surface.wallpaperPath, "")
        verify(!bad.surface.hasWallpaper)
    }

    function test_AT01_AT04_field_cleared() {
        var t = make({})
        submit(t, "wrong")
        compare(t.surface.passwordText, "")
        tryCompare(t.auth, "state", "failed")
        compare(t.surface.passwordText, "")
        compare(t.auth.status, "Wrong password")
        submit(t, "right")
        tryCompare(t.auth, "state", "unlocked")
        compare(t.surface.passwordText, "")
        compare(t.fake.responses, ["wrong", "right"])
    }

    function test_AT04_planted_password() {
        var t = make({})
        submit(t, "PLANTED-7431-secret")
        compare(t.surface.passwordText, "")
        tryCompare(t.auth, "state", "failed")
        compare(t.surface.passwordText, "")
        verify(t.auth.status.indexOf("PLANTED") < 0)
        compare(t.auth._pending, "")
    }

    function test_AT06_shake() {
        var t = make({})
        submit(t, "wrong")
        tryCompare(t.auth, "state", "failed")
        verify(t.surface.shake.running)
    }

    function test_AT06_reduced_motion() {
        NovaScale.reducedMotion = true
        var t = make({})
        submit(t, "wrong")
        tryCompare(t.auth, "state", "failed")
        verify(!t.surface.shake.running)
        NovaScale.reducedMotion = false
    }

    function test_AT07_escape_clears() {
        var t = make({})
        t.surface.field.text = "abc"
        t.surface.field.forceActiveFocus()
        keyClick(Qt.Key_Escape)
        compare(t.surface.passwordText, "")
    }

    function test_AT14_caps_and_checking() {
        var t = make({capsLock: true})
        compare(t.surface.statusText, "Caps Lock is on")
        t.surface.capsLock = false
        compare(t.surface.statusText, "")
        submit(t, "x")
        compare(t.auth.state, "checking")
        compare(t.surface.statusText, "Checking…")
        compare(t.surface.field.enabled, false)
        tryCompare(t.auth, "state", "failed")
        compare(t.surface.field.enabled, true)
    }

    function test_empty_enter_does_nothing() {
        var t = make({})
        t.surface.field.accepted()
        compare(t.auth.state, "idle")
    }
}
