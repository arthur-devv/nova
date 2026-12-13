import QtQuick
import QtTest
import "../../home/.config/hypr/scripts/quickshell/shell/NotificationPopupLogic.js" as L

// U-level tests of the pure decision logic.
TestCase {
    name: "PopupLogic"

    function test_window_selection() {
        const windows = [
            { address: "0x1", app: "Firefox", focusHistoryID: 4 },
            { address: "0x2", app: "firefox", focusHistoryID: 1 },
            { address: "0x3", app: "com.example.Chat", focusHistoryID: 0 },
            { address: "0x4", app: "other", initialClass: "CustomApp" }
        ]
        compare(L.matchWindow(windows, "Firefox", "", null).address, "0x2")
        compare(L.matchWindow(windows, "Chat", "firefox.desktop", null).address, "0x2")
        compare(L.matchWindow(windows, "Chat", "", null).address, "0x3")
        compare(L.matchWindow(windows, "Custom", "", {startupClass:"CustomApp"}).address, "0x4")
        compare(L.matchWindow(windows, "Fire", "", null), null)
        compare(L.matchWindow([], "Firefox", "firefox", null), null)
    }

    function test_AT01_show_decision() {
        verify(L.shouldShow({ muted: false, appEnabled: true, urgency: 1, transient: false }), "normal shown")
        verify(!L.shouldShow({ muted: true, appEnabled: true, urgency: 1, transient: false }), "muted hidden")
        verify(L.shouldShow({ muted: true, appEnabled: true, urgency: 2, transient: false }), "muted+critical shown")
        verify(!L.shouldShow({ muted: false, appEnabled: false, urgency: 2, transient: false }), "disabled+critical hidden")
        verify(!L.shouldShow({ muted: true, appEnabled: false, urgency: 2, transient: false }), "muted+disabled+critical hidden")
        verify(!L.shouldShow({ muted: false, appEnabled: true, urgency: 0, transient: true }), "low+transient hidden")
        verify(L.shouldShow({ muted: false, appEnabled: true, urgency: 0, transient: false }), "low shown")
        verify(L.shouldShow({ muted: false, appEnabled: true, urgency: 1, transient: true }), "normal transient shown")
    }

    function test_AT03_timeouts() {
        compare(L.timeoutMs(1, 10), 10000)
        compare(L.timeoutMs(1, 60), 30000)
        compare(L.timeoutMs(1, 1), 2000)
        compare(L.timeoutMs(1, 0), 6000)
        compare(L.timeoutMs(1, -1), 6000)
        compare(L.timeoutMs(0, 0), 4000)
        compare(L.timeoutMs(2, 0), -1)
        compare(L.timeoutMs(2, 10), -1)
        compare(L.timeoutMs(1, NaN), 6000)
    }

    function test_AT04_resume() {
        compare(L.resumeRemaining(300), 1500)
        compare(L.resumeRemaining(4000), 4000)
        compare(L.resumeRemaining(-1), -1)
    }

    function test_AT09_relative_time() {
        compare(L.relativeTime(10000), "now")
        compare(L.relativeTime(125000), "2 min")
        compare(L.relativeTime(2 * 3600 * 1000), "2 h")
        compare(L.relativeTime(-5), "now")
        compare(L.relativeTime(3 * 86400000), "3 d")
    }

    function test_AT05_sanitize() {
        compare(L.sanitizeBody("a<script>alert(1)</script>b"), "ab")
        compare(L.sanitizeBody("x<img src=\"http://x.invalid/a.png\">y"), "xy")
        compare(L.sanitizeBody("<b>bold</b> and <i>it</i>"), "<b>bold</b> and <i>it</i>")
        compare(L.sanitizeBody("<b>open"), "<b>open</b>")
        compare(L.sanitizeBody("stray</b>"), "stray")
        compare(L.sanitizeBody("<span style=\"x\">t</span>"), "t")
        compare(L.sanitizeBody("a &amp; b &lt;c&gt;"), "a &amp; b &lt;c&gt;")
        compare(L.sanitizeBody("<a href=\"https://example.invalid/x\">go</a>"), "<a href=\"https://example.invalid/x\">go</a>")
        compare(L.sanitizeBody("<a href=\"javascript:alert(1)\">go</a>"), "go")
        compare(L.sanitizeBody("<a href=\"file:///etc/passwd\">go</a>"), "go")
        compare(L.sanitizeBody("&lt;script&gt;x&lt;/script&gt;"), "&lt;script&gt;x&lt;/script&gt;")
        compare(L.sanitizeBody("<a href='https://x.invalid/\"'>q</a>"), "q")
        compare(L.sanitizeBody(null), "")
    }

    function test_AT11_link_allowed() {
        verify(L.isLinkAllowed("https://example.invalid"))
        verify(L.isLinkAllowed("http://example.invalid/a?b=1"))
        verify(!L.isLinkAllowed("file:///etc/passwd"))
        verify(!L.isLinkAllowed("javascript:alert(1)"))
        verify(!L.isLinkAllowed("https://a b"))
        verify(!L.isLinkAllowed("-oProxy=x"))
        verify(!L.isLinkAllowed(""))
        verify(!L.isLinkAllowed(undefined))
    }

    function test_icon_chain() {
        compare(L.pickIcon("/tmp/i.png", "mail", "").kind, "app")
        compare(L.pickIcon("", "mail", "").kind, "app")
        compare(L.pickIcon("", "mail", "").source, "image://icon/mail")
        compare(L.pickIcon("", "", "/usr/share/x.png").source, "file:///usr/share/x.png")
        compare(L.pickIcon("", "", "").kind, "generic")
        compare(L.pickIcon("", "http://evil.invalid/x.png", "").kind, "generic")
    }

    function test_actions_and_screens() {
        var acts = [{id:"default",text:"Open"},{id:"a",text:"A"},{id:"b",text:"B"},{id:"c",text:"C"},{id:"d",text:"D"}]
        var v = L.visibleActions(acts)
        compare(v.length, 3)
        compare(v[0].id, "a")
        var scr = [{name:"A"},{name:"B"}]
        compare(L.pickScreen(scr, "B").name, "B")
        compare(L.pickScreen(scr, "zz").name, "A")
        compare(L.pickScreen([], "A"), null)
    }
}
