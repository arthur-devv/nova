import QtQuick
import QtTest
import "../../system/sddm/nova"

Item {
    id: host
    width: 1280
    height: 720

    Component {
        id: sddmStub
        QtObject {
            property bool canPowerOff: true
            property bool canReboot: true
            property bool canSuspend: true
            property var loginCalls: []
            property int suspendCalls: 0
            property int rebootCalls: 0
            property int powerOffCalls: 0
            signal loginSucceeded()
            signal loginFailed()
            function login(u, p, s) { loginCalls.push([u, p, s]) }
            function suspend() { suspendCalls++ }
            function reboot() { rebootCalls++ }
            function powerOff() { powerOffCalls++ }
        }
    }
    Component {
        id: usersOne
        ListModel {
            property int lastIndex: 0
            ListElement { name: "ada"; realName: "Ada Example"; icon: "" }
        }
    }
    Component {
        id: usersThree
        ListModel {
            property int lastIndex: 1
            ListElement { name: "ada"; realName: "Ada Example"; icon: "" }
            ListElement { name: "bob"; realName: ""; icon: "" }
            ListElement { name: "cy"; realName: "Cy Example"; icon: "" }
        }
    }
    Component {
        id: sessionsStub
        ListModel {
            property int lastIndex: -1
            ListElement { name: "Plasma"; file: "plasma.desktop" }
            ListElement { name: "Hyprland"; file: "hyprland.desktop" }
            ListElement { name: "Sway"; file: "sway.desktop" }
        }
    }
    Component { id: kbStub; QtObject { property bool capsLock: false } }
    Component { id: loginComp; NovaLogin { anchors.fill: parent } }

    TestCase {
        name: "NovaLogin"
        when: windowShown

        function make(opts) {
            opts = opts || {}
            var s = createTemporaryObject(sddmStub, host)
            var um = createTemporaryObject(opts.three ? usersThree : usersOne, host)
            var sm = createTemporaryObject(sessionsStub, host)
            if (opts.sessionLast !== undefined) sm.lastIndex = opts.sessionLast
            if (opts.userLast !== undefined) um.lastIndex = opts.userLast
            var kb = createTemporaryObject(kbStub, host)
            var item = createTemporaryObject(loginComp, host, {
                sddmApi: s, userModelApi: um, sessionModelApi: sm,
                keyboardApi: kb, cfg: opts.cfg === undefined ? ({}) : opts.cfg
            })
            return { item: item, sddm: s, kb: kb }
        }
        function child(item, name) {
            function walk(o) {
                if (o.objectName === name) return o
                var kids = o.children
                for (var i = 0; i < kids.length; ++i) {
                    var r = walk(kids[i]); if (r) return r
                }
                return null
            }
            return walk(item)
        }

        function test_AT01_loads() {
            var a = make()
            verify(a.item !== null)
            compare(a.item.users.length, 1)
            var b = make({ three: true })
            compare(b.item.users.length, 3)
            compare(b.item.sessions.length, 3)
        }

        function test_lock_layout() {
            var a = make()
            var content = child(a.item, "lockContent")
            var pw = child(a.item, "passwordField")
            tryVerify(function() { return content.height > 200 })
            compare(content.x + content.width / 2, host.width / 2)
            verify(Math.abs(content.y + content.height / 2 - host.height / 2) <= 0.5)
            compare(child(a.item, "clockText").font.pixelSize, 112)
            compare(pw.parent.width, 324)
            compare(pw.parent.height, 48)
            // the card sits inside the centred block, below the clock
            var card = child(a.item, "loginCard")
            verify(card.mapToItem(a.item, 0, 0).y > child(a.item, "dateText").mapToItem(a.item, 0, 0).y)
            compare(child(a.item, "avatar").visible, true)
            // no picture: the initial stays; SDDM's generic silhouette is ignored
            compare(child(a.item, "face").source.toString(), "")
            verify(child(a.item, "sessionCombo").y > content.y + content.height)
            pw.text = "clear me"
            keyClick(Qt.Key_Escape)
            compare(pw.text, "")
            compare(a.sddm.loginCalls.length, 0)
        }

        function test_AT02_initial_state() {
            var a = make({ three: true })
            verify(child(a.item, "passwordField").activeFocus)
            compare(a.item.userIndex, 1)
            compare(a.item.sessionIndex, 1)          // invalid lastIndex -> Hyprland
            var b = make({ three: true, sessionLast: 2, userLast: 2 })
            compare(b.item.sessionIndex, 2)
            compare(b.item.userIndex, 2)
            var c = make({ sessionLast: 99 })
            compare(c.item.sessionIndex, 1)
            var d = make()
            d.item.sessionRep.model.clear()
            d.item.rebuildSessions()
            compare(d.item.initialSessionIndex(), 0)  // no Hyprland -> 0
        }

        function test_AT03_login_once() {
            var a = make({ three: true })
            var pw = child(a.item, "passwordField")
            var btn = child(a.item, "loginButton")
            verify(pw.activeFocus)
            keyClick("s"); keyClick("e"); keyClick("c")
            compare(pw.text, "sec")
            keyClick(Qt.Key_Return)
            compare(a.sddm.loginCalls.length, 1)
            compare(a.sddm.loginCalls[0][0], "bob")
            compare(a.sddm.loginCalls[0][1], "sec")
            compare(a.sddm.loginCalls[0][2], 1)
            compare(pw.text, "")
            verify(!pw.enabled)
            verify(!btn.enabled)
            a.item.doLogin()
            compare(a.sddm.loginCalls.length, 1)
            a.sddm.loginFailed()
            verify(pw.enabled)
            verify(btn.enabled)
        }

        function test_AT03b_empty_password_allowed() {
            var a = make()
            a.item.doLogin()
            compare(a.sddm.loginCalls.length, 1)
            compare(a.sddm.loginCalls[0][1], "")
        }

        function test_AT04_failed() {
            var a = make()
            var pw = child(a.item, "passwordField")
            var err = child(a.item, "errorText")
            verify(!err.visible)
            pw.text = "bad"
            a.item.doLogin()
            a.sddm.loginFailed()
            compare(pw.text, "")
            verify(pw.activeFocus)
            verify(err.visible)
            compare(err.text, "Wrong password. Try again.")
            compare(a.item.shakeCount, 1)
            var b = make({ cfg: { animations: "FALSE" } })
            b.item.doLogin()
            b.sddm.loginFailed()
            compare(b.item.shakeCount, 0)
            compare(b.item.shakeX, 0)
        }

        function test_AT05_caps() {
            var a = make()
            var caps = child(a.item, "capsText")
            verify(!caps.visible)
            a.kb.capsLock = true
            verify(caps.visible)
            compare(caps.text, "Caps Lock is on")
            a.kb.capsLock = false
            verify(!caps.visible)
        }

        function test_AT06_power() {
            var a = make()
            var sus = child(a.item, "suspendButton")
            var reb = child(a.item, "rebootButton")
            var off = child(a.item, "powerOffButton")
            verify(sus.visible && reb.visible && off.visible)
            sus.clicked()
            compare(a.sddm.suspendCalls, 1)
            reb.clicked()
            compare(a.sddm.rebootCalls, 0)
            compare(reb.text, "Press again to restart")
            reb.clicked()
            compare(a.sddm.rebootCalls, 1)
            off.clicked()
            compare(a.sddm.powerOffCalls, 0)
            compare(off.text, "Press again to shut down")
            a.item.confirmTimer.triggered()           // simulated 4 s timeout
            compare(off.text, "Shut down")
            off.clicked()
            compare(a.sddm.powerOffCalls, 0)
            off.clicked()
            compare(a.sddm.powerOffCalls, 1)
            compare(a.item.confirmTimer.interval, 4000)
            a.sddm.canSuspend = false; a.sddm.canReboot = false; a.sddm.canPowerOff = false
            verify(!sus.visible && !reb.visible && !off.visible)
        }

        function test_AT07_users() {
            var a = make()
            verify(child(a.item, "userText").visible)
            verify(!child(a.item, "userCombo").visible)
            compare(child(a.item, "userText").text, "Ada Example")
            var b = make({ three: true })
            verify(!child(b.item, "userText").visible)
            verify(child(b.item, "userCombo").visible)
            compare(b.item.userLabels[1], "bob")
            var c = make({ three: true, cfg: { allowManualUser: "true" } })
            var mf = child(c.item, "manualUserField")
            verify(!mf.visible)
            compare(c.item.userLabels.length, 4)
            compare(c.item.userLabels[3], "Other user…")
            c.item.userIndex = 3
            verify(mf.visible)
            mf.text = "zed"
            c.item.doLogin()
            compare(c.sddm.loginCalls[0][0], "zed")
        }

        function test_AT08_config_fallback() {
            var a = make({ cfg: { clock24: "maybe", colorBase: "red", typeface: "", animations: "x" } })
            compare(a.item.clock24, true)
            compare(a.item.animationsOn, true)
            compare(a.item.typeface, "Inter")
            compare(String(a.item.colorBase), "#23262e")
            compare(String(a.item.colorError), "#e08f9b")
            compare(a.item.allowManualUser, false)
            verify(/^\d\d:\d\d$/.test(child(a.item, "clockText").text))
            var b = make({ cfg: { clock24: "false" } })
            verify(/(AM|PM)/i.test(child(b.item, "clockText").text))
            var c = make({ cfg: null })
            compare(c.item.clock24, true)
        }
    }
}
