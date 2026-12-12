.pragma library

// Pure mapping logic for the Nova top bar (CR-013). No Quickshell types here,
// so every function can be tested with plain data.

var MIN_WORKSPACE = 5      // ids 1..5 always shown
var MAX_WORKSPACE = 10     // higher ids are ignored

// ---- workspaces ---------------------------------------------------------

// existing: [{id (number or numeric string), name, windows (count or bool)}]
// activeId: id of the monitor's active workspace (or null).
// Returns [{wsId: "1", wsState: "active"|"occupied"|"empty"}] in numeric order.
function buildWorkspaces(existing, activeId) {
    var byId = {}
    var list = existing || []
    for (var i = 0; i < list.length; i++) {
        var w = list[i]
        if (!w) continue
        var name = String(w.name === undefined || w.name === null ? w.id : w.name)
        // special and named workspaces are excluded: the name must be the id
        if (!/^[0-9]+$/.test(String(w.id)) || String(w.id) !== name) continue
        var id = parseInt(w.id, 10)
        if (id < 1 || id > MAX_WORKSPACE) continue
        byId[id] = !!w.windows && w.windows !== 0
    }
    var active = (activeId === null || activeId === undefined) ? -1 : parseInt(activeId, 10)
    var out = []
    for (var n = 1; n <= MAX_WORKSPACE; n++) {
        if (n > MIN_WORKSPACE && !(n in byId)) continue
        out.push({
            wsId: String(n),
            wsState: n === active ? "active" : (byId[n] ? "occupied" : "empty")
        })
    }
    return out
}

function activeIndex(model) {
    for (var i = 0; i < model.length; i++)
        if (model[i].wsState === "active") return i
    return 0
}

// Next/previous id when scrolling; null at the ends (no wrapping).
function scrollTarget(model, currentIndex, direction) {
    var i = currentIndex + (direction > 0 ? 1 : -1)
    return (i < 0 || i >= model.length) ? null : model[i].wsId
}

// Only digits reach the dispatch string.
function workspaceDispatch(id) {
    return /^[0-9]+$/.test(String(id)) ? "workspace " + String(id) : ""
}

// ---- network ------------------------------------------------------------

function wifiBars(signal) {
    if (signal === null || signal === undefined || isNaN(signal)) return 0
    if (signal < 25) return 1
    if (signal < 50) return 2
    if (signal < 75) return 3
    return 4
}

// -> {visible, icon: wifi|ethernet|vpn|disconnected|airplane, bars, badge, tooltip}
function networkInfo(net) {
    if (!net || !net.available || net.state === "unavailable")
        return { visible: false, icon: "", bars: 0, badge: "", tooltip: "" }
    var connected = net.state === "connected"
    var name = net.name ? String(net.name) : ""
    var tooltip = connected ? (name ? "Connected to " + name : "Connected")
                : net.state === "connecting" ? "Connecting" : "Disconnected"
    if (net.airplane)
        return { visible: true, icon: "airplane", bars: 0, badge: "", tooltip: tooltip }
    if (!connected)
        return { visible: true, icon: "disconnected", bars: 0, badge: "", tooltip: tooltip }
    if (net.kind === "vpn")
        return { visible: true, icon: "vpn", bars: 0, badge: "vpn", tooltip: tooltip }
    if (net.kind === "ethernet")
        return { visible: true, icon: "ethernet", bars: 0, badge: "", tooltip: tooltip }
    if (net.kind === "wifi")
        return { visible: true, icon: "wifi", bars: wifiBars(net.signal), badge: "", tooltip: tooltip }
    return { visible: true, icon: "ethernet", bars: 0, badge: "", tooltip: tooltip }
}

// ---- bluetooth ----------------------------------------------------------

function bluetoothInfo(bt) {
    if (!bt || !bt.available)
        return { visible: false, filled: false, count: 0, tooltip: "" }
    var count = bt.connected > 0 ? bt.connected | 0 : 0
    var names = []
    var devices = bt.devices || []
    for (var i = 0; i < devices.length; i++)
        if (devices[i] && devices[i].name) names.push(String(devices[i].name))
    var tip
    if (!bt.powered) tip = "Bluetooth off"
    else if (names.length === 0) tip = count > 0 ? count + " connected" : "Bluetooth on"
    else {
        tip = names.slice(0, 3).join(", ")
        if (names.length > 3) tip += " +" + (names.length - 3)
    }
    return { visible: true, filled: !!bt.powered, count: count, tooltip: tip }
}

// ---- sound --------------------------------------------------------------

function soundTooltip(audio) {
    if (!audio) return ""
    return audio.muted ? "Muted" : "Volume " + Math.round(audio.volume) + " %"
}

// ---- battery ------------------------------------------------------------

function batteryInfo(power) {
    var none = { visible: false, percent: 0, charging: false, band: "normal", text: "", tooltip: "" }
    if (!power || !power.available || !power.batteries || power.batteries.length === 0)
        return none
    var list = power.batteries
    var percent = power.combinedPercent
    if (percent === null || percent === undefined || isNaN(percent))
        percent = list[0].percent
    if (percent === null || percent === undefined || isNaN(percent)) percent = 0
    percent = Math.max(0, Math.min(100, Math.round(percent)))
    var charging = false
    for (var i = 0; i < list.length; i++)
        if (list[i].state === "charging") charging = true
    var band = "normal"
    if (!charging) {
        if (percent < 10) band = "error"
        else if (percent < 20) band = "warning"
    }
    var first = list[0]
    var minutes = first.minutesRemaining
    var known = minutes !== null && minutes !== undefined && isFinite(minutes)
    var state = first.state
    if (charging) state = "charging"
    var tooltip
    if (known && charging) tooltip = "Full in " + durationText(minutes)
    else if (known && state === "discharging") tooltip = durationText(minutes) + " left"
    else tooltip = percent + " % — " + (state || "unknown")
    return { visible: true, percent: percent, charging: charging, band: band,
             text: percent + "%", tooltip: tooltip }
}

function durationText(minutes) {
    var m = Math.max(0, Math.round(minutes))
    var h = Math.floor(m / 60)
    var r = m % 60
    if (h === 0) return r + " min"
    if (r === 0) return h + " h"
    return h + " h " + r + " min"
}

// ---- keyboard -----------------------------------------------------------

function keyboardInfo(kb) {
    if (!kb || !kb.layouts || kb.layouts.length <= 1)
        return { visible: false, text: "", tooltip: "" }
    return { visible: true, text: String(kb.short || ""), tooltip: String(kb.layout || "") }
}

// ---- notifications ------------------------------------------------------

// model: a ListModel-like (count + get(i)), a plain array, or null.
function hasUnread(model) {
    if (!model) return false
    if (Array.isArray(model)) {
        for (var a = 0; a < model.length; a++)
            if (model[a] && model[a].isRead === false) return true
        return false
    }
    var n = model.count || 0
    for (var i = 0; i < n; i++) {
        var row = model.get(i)
        if (row && row.isRead === false) return true
    }
    return false
}

// ---- clock --------------------------------------------------------------

function is12Hour(timeFormat) {
    // look for an AM/PM marker outside quotes
    var f = String(timeFormat || "").replace(/'[^']*'/g, "")
    return /[aA]/.test(f)
}

function msToNextMinute(now) {
    var ms = 60000 - (now.getSeconds() * 1000 + now.getMilliseconds())
    return ms <= 0 ? 60000 : ms
}

// ---- selection ----------------------------------------------------------

function isActive(activeWidget, names) {
    return names.indexOf(activeWidget) >= 0
}

// ---- overlap ------------------------------------------------------------

// Decides what the centre group shows. The centre group is centred on the
// window; MusicBar is dropped first, then the date.
//   total: window width; leftW/rightW: side group widths; margin, gap: spacing
//   clockW: clock text only; dateW: extra width of the date; musicW: music bar
//   showDate/showMusic: wanted (preferences and player presence)
function centrePlan(total, leftW, rightW, margin, gap, clockW, dateW, musicW, showDate, showMusic) {
    var leftEdge = margin + leftW + gap
    var rightEdge = total - margin - rightW - gap
    var half = Math.min(total / 2 - leftEdge, rightEdge - total / 2)
    function width(date, music) {
        var w = clockW + (date ? dateW : 0)
        if (music) w += gap + musicW
        return w
    }
    function fits(date, music) { return width(date, music) / 2 <= half }
    var date = !!showDate, music = !!showMusic
    if (!fits(date, music)) music = false
    if (!fits(date, music)) date = false
    return { music: music, date: date, width: width(date, music), fits: fits(date, music) }
}

// ==== CR-031: bottom bar helpers ===========================================

function pad2(n) { return (n < 10 ? "0" : "") + n }

// "HH:mm", or "h:mm AM" / "h:mm PM" when twelveHour.
function formatClock(d, twelveHour) {
    var h = d.getHours(), m = pad2(d.getMinutes())
    if (!twelveHour) return pad2(h) + ":" + m
    return ((h % 12) === 0 ? 12 : h % 12) + ":" + m + " " + (h < 12 ? "AM" : "PM")
}

// Normalises the sound level to a whole percent. The status service reports
// 0..100; a value strictly between 0 and 1 is read as a fraction (0.8 -> 80).
function volumePercent(v) {
    var n = Number(v)
    if (!isFinite(n) || n < 0) return 0
    if (n > 0 && n < 1) n *= 100
    return Math.round(n)
}

// -> "80%" or "Muted"
function soundText(audio) {
    if (!audio) return ""
    return audio.muted ? "Muted" : volumePercent(audio.volume) + "%"
}

// Parses an ISO-8601 string as local time when it has no zone. Returns a Date
// or null. Plain strings only; nothing is evaluated.
function parseLocal(s) {
    if (typeof s !== "string") return null
    var m = /^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?)?(Z|[+-]\d{2}:?\d{2})?$/.exec(s.trim())
    if (!m) return null
    var d
    if (m[7]) {
        if (m[4] === undefined) return null
        d = new Date(s.trim())
    } else {
        d = new Date(+m[1], +m[2] - 1, +m[3], +(m[4] || 0), +(m[5] || 0), +(m[6] || 0), 0)
        if (d.getMonth() !== +m[2] - 1 || d.getDate() !== +m[3]) return null   // e.g. 2026-02-31
    }
    return isNaN(d.getTime()) ? null : d
}

function eventTitle(e) {
    var t = (e && typeof e.summary === "string") ? e.summary.trim() : ""
    return t === "" ? "(no title)" : t
}

// The agenda pill's event (spec CR-031 L3): { title, when } for the running
// event, else the next one today, else today's all-day event; null when there
// is nothing. Never throws.
function agendaParts(events, needsSignIn, now, twelveHour) {
    var list = Array.isArray(events) ? events : []
    var t0 = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
    var t1 = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1).getTime()
    var t = now.getTime()
    var running = [], later = [], allDay = []
    for (var i = 0; i < list.length; i++) {
        var e = list[i]
        if (!e || typeof e !== "object") continue
        var s = parseLocal(e.start), f = parseLocal(e.end)
        if (!s || !f) continue
        var a = s.getTime(), b = f.getTime()
        var title = eventTitle(e)
        if (e.allDay === true) {
            if (b <= a) b = a + 86400000
            if (a < t1 && b > t0) allDay.push({ title: title, start: a })
            continue
        }
        if (b < a) continue
        if (a <= t && t < b) running.push({ title: title, start: a })
        else if (a > t && a < t1) later.push({ title: title, start: a })
    }
    function order(x, y) { return x.start - y.start || (x.title < y.title ? -1 : x.title > y.title ? 1 : 0) }
    if (running.length) return { title: running.sort(order)[0].title, when: "now" }
    if (later.length) {
        var n = later.sort(order)[0]
        var mins = Math.max(1, Math.ceil((n.start - t) / 60000))
        if (mins <= 60) return { title: n.title, when: "in " + mins + " min" }
        return { title: n.title, when: formatClock(new Date(n.start), twelveHour) }
    }
    if (allDay.length) return { title: allDay.sort(order)[0].title, when: "today" }
    return null
}

// The whole agenda as one line, "Title · when", or "" (tooltip, screen readers).
function agendaLine(events, needsSignIn, now, twelveHour) {
    var p = agendaParts(events, needsSignIn, now, twelveHour)
    return p ? p.title + " · " + p.when : ""
}

// Crowding (spec L10). available: window width. widths:
//   left, right: group widths excluding music; music: MusicBar width;
//   agendaLine (event timing), calendarWord (event title, or "Calendar"),
//   date: widths of the hideable right-hand parts;
//   margin, gap: outer margin and spacing (optional, 0).
// Parts are hidden in the order MusicBar, timing, title, date until
// the right group clears the left group.
// Returns { music, agendaLine, calendarWord, date } where true means "hide".
function crowdingPlan(available, widths) {
    var w = widths || {}
    function num(k) { var v = Number(w[k]); return isFinite(v) && v > 0 ? v : 0 }
    var margin = num("margin"), gap = num("gap")
    var hide = { music: false, agendaLine: false, calendarWord: false, date: false }
    var order = ["music", "agendaLine", "calendarWord", "date"]
    function fits() {
        var right = num("right")
        if (hide.agendaLine) right -= num("agendaLine")
        if (hide.calendarWord) right -= num("calendarWord")
        if (hide.date) right -= num("date")
        var leftEdge = margin + num("left") + gap
        var rightEdge = available - margin - right - gap
        if (!hide.music && num("music") > 0) rightEdge -= num("music") + gap
        if (leftEdge > rightEdge) return false
        return true
    }
    for (var i = 0; i < order.length && !fits(); i++) hide[order[i]] = true
    return hide
}

// Network item (L6): shown only when there is no connection.
function networkOffline(info) {
    return !!info && info.visible && (info.icon === "disconnected" || info.icon === "airplane")
}
