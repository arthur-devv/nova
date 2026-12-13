.pragma library
// Decision logic for notification popups (CR-014). Pure functions, no I/O,
// so it can be tested without a compositor.

var MAX_CARDS = 4
var MAX_ACTIONS = 3
var MIN_TIMEOUT_MS = 2000
var MAX_TIMEOUT_MS = 30000
var NORMAL_TIMEOUT_MS = 6000
var LOW_TIMEOUT_MS = 4000
var MIN_RESUME_MS = 1500
var NEVER = -1

// Quickshell NotificationUrgency: Low = 0, Normal = 1, Critical = 2.
function urgencyName(u) {
    if (u === 2 || u === "critical") return "critical"
    if (u === 0 || u === "low") return "low"
    return "normal"
}

// o: { muted, appEnabled, urgency, transient }
function shouldShow(o) {
    var urgency = urgencyName(o.urgency)
    if (o.appEnabled === false) return false
    if (urgency === "low" && o.transient === true) return false
    if (o.muted === true && urgency !== "critical") return false
    return true
}

// expireSeconds: the sender's expire timeout in seconds (<= 0 or missing = none).
// Returns milliseconds, or NEVER for critical notifications.
function timeoutMs(urgency, expireSeconds) {
    var u = urgencyName(urgency)
    if (u === "critical") return NEVER
    var s = Number(expireSeconds)
    if (isFinite(s) && s > 0)
        return Math.min(MAX_TIMEOUT_MS, Math.max(MIN_TIMEOUT_MS, Math.round(s * 1000)))
    return u === "low" ? LOW_TIMEOUT_MS : NORMAL_TIMEOUT_MS
}

// Remaining time after the pointer leaves: never less than 1.5 s.
function resumeRemaining(remainingMs) {
    if (remainingMs === NEVER) return NEVER
    return Math.max(remainingMs, MIN_RESUME_MS)
}

function relativeTime(ageMs) {
    var s = Math.floor(Math.max(0, Number(ageMs) || 0) / 1000)
    if (s < 60) return "now"
    var m = Math.floor(s / 60)
    if (m < 60) return m + " min"
    var h = Math.floor(m / 60)
    if (h < 24) return h + " h"
    return Math.floor(h / 24) + " d"
}

// ---- markup
function isLinkAllowed(url) {
    if (typeof url !== "string" || url.length > 2048) return false
    return /^https?:\/\/[^\s\u0000-\u001f\u007f"'<>]+$/i.test(url)
}

function _decode(t) {
    return t.replace(/&(lt|gt|amp|quot|apos|#39|#x27|nbsp);/gi, function (m, e) {
        switch (e.toLowerCase()) {
        case "lt": return "<"
        case "gt": return ">"
        case "amp": return "&"
        case "quot": return '"'
        case "nbsp": return " "
        default: return "'"
        }
    })
}

function escapeText(t) {
    return t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
}

// Body markup to Qt StyledText: only <b>, <i> and <a href="http(s)://...">
// survive; every other tag is dropped (script/style with their content).
function sanitizeBody(body) {
    var tokens = String(body === undefined || body === null ? "" : body).match(/<[^>]*>|[^<]+|</g) || []
    var out = ""
    var open = []
    var skip = 0
    for (var i = 0; i < tokens.length; i++) {
        var tok = tokens[i]
        if (tok.charAt(0) !== "<" || tok === "<") {
            if (skip === 0) out += escapeText(_decode(tok))
            continue
        }
        var m = /^<\s*(\/?)\s*([a-zA-Z0-9]+)([^>]*)>$/.exec(tok)
        if (!m) continue
        var closing = m[1] === "/"
        var name = m[2].toLowerCase()
        if (name === "script" || name === "style") {
            if (closing) { if (skip > 0) skip-- }
            else if (!/\/\s*$/.test(m[3])) skip++
            continue
        }
        if (skip > 0) continue
        if (name === "br" && !closing) { out += "<br>"; continue }
        if (name !== "b" && name !== "i" && name !== "a") continue
        if (closing) {
            var at = open.lastIndexOf(name)
            if (at < 0) continue
            while (open.length > at) out += "</" + open.pop() + ">"
            continue
        }
        if (name === "a") {
            var h = /href\s*=\s*(?:"([^"]*)"|'([^']*)')/i.exec(m[3])
            var href = h ? _decode(h[1] !== undefined ? h[1] : h[2]) : ""
            if (!isLinkAllowed(href)) continue
            out += '<a href="' + href + '">'
        } else {
            out += "<" + name + ">"
        }
        open.push(name)
    }
    while (open.length > 0) out += "</" + open.pop() + ">"
    return out
}

// ---- icon
function _iconSource(v) {
    if (typeof v !== "string" || v === "") return ""
    if (v.charAt(0) === "/") return "file://" + v
    if (/^(file:\/\/|image:\/\/|data:image\/)/.test(v)) return v
    if (/^[A-Za-z0-9._-]+$/.test(v)) return "image://icon/" + v
    return ""
}

var GENERIC_ICON = "image://icon/preferences-system-notifications"

// Fallback chain: app logo, notification image, generic bell.
function pickIcon(image, appIcon, rowIcon) {
    var order = [["app", appIcon], ["app", rowIcon], ["image", image]]
    for (var i = 0; i < order.length; i++) {
        var s = _iconSource(order[i][1])
        if (s !== "") return { kind: order[i][0], source: s }
    }
    return { kind: "generic", source: GENERIC_ICON }
}

// ---- screens
// Screen with the given name, else the first one, else null.
function pickScreen(screens, name) {
    if (!screens || screens.length === 0) return null
    for (var i = 0; i < screens.length; i++)
        if (screens[i].name === name) return screens[i]
    return screens[0]
}

// Visible actions: no "default", at most MAX_ACTIONS.
function visibleActions(actions) {
    var out = []
    for (var i = 0; i < actions.length && out.length < MAX_ACTIONS; i++)
        if (actions[i].id !== "default" && actions[i].text !== "") out.push(actions[i])
    return out
}

// Match application identifiers only. Titles may contain arbitrary page or message text.
function matchWindow(windows, appName, desktopId, entry) {
    function key(value) {
        return String(value || "").toLowerCase().replace(/\.desktop$/, "").replace(/[\s_-]/g, "")
    }
    const ids = [desktopId, entry && entry.startupClass, entry && entry.id].map(key).filter(Boolean)
    const names = [appName, entry && entry.name].map(key).filter(Boolean)
    let best = null, bestScore = 0, bestRank = Infinity
    for (const w of windows) {
        if (!w.address || w.mapped === false) continue
        let score = 0
        for (const value of [w.app, w.initialClass]) {
            const id = key(value)
            if (!id) continue
            if (ids.includes(id)) score = 3
            else if (names.includes(id)) score = Math.max(score, 2)
            else if (id.includes(".") && names.includes(id.split(".").pop())) score = Math.max(score, 1)
        }
        const rank = w.focusHistoryID >= 0 ? w.focusHistoryID : Infinity
        if (score && (score > bestScore || (score === bestScore && rank < bestRank))) {
            best = w
            bestScore = score
            bestRank = rank
        }
    }
    return best
}
