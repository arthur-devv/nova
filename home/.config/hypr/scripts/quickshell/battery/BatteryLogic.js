.pragma library

// Pure helpers for the battery panel (CR-018). Every function accepts any
// input and never throws; garbage is treated as "no data".

var PROFILE_ORDER = [
    { name: "power-saver", label: "Power saver" },
    { name: "balanced", label: "Balanced" },
    { name: "performance", label: "Performance" }
]

var STATE_WORDS = {
    "charging": "Charging",
    "discharging": "Discharging",
    "full": "Full",
    "not-charging": "Not charging"
}

function isObject(v) {
    return v !== null && typeof v === "object" && !Array.isArray(v)
}

function isNumber(v) {
    return typeof v === "number" && isFinite(v)
}

function batteries(power) {
    if (!isObject(power) || !Array.isArray(power.batteries))
        return []
    return power.batteries.filter(isObject)
}

// Clamp to 0-100 and round; missing or non-numeric counts as 0.
function clampPercent(v) {
    if (!isNumber(v))
        return 0
    return Math.round(Math.min(100, Math.max(0, v)))
}

function stateOf(battery) {
    return isObject(battery) && typeof battery.state === "string" ? battery.state : ""
}

function durationText(minutes) {
    if (!isNumber(minutes) || minutes < 0)
        return ""
    var total = Math.round(minutes)
    if (total < 60)
        return total + " min"
    var h = Math.floor(total / 60)
    var m = total % 60
    return m === 0 ? h + " h" : h + " h " + m + " min"
}

function bandFor(percent, charging) {
    if (charging)
        return "normal"
    if (percent < 10)
        return "error"
    if (percent < 20)
        return "warning"
    return "normal"
}

function statusLine(list, power, time) {
    list = Array.isArray(list) ? list : []
    var states = list.map(stateOf)
    var t = durationText(time)
    if (states.indexOf("charging") >= 0)
        return t !== "" ? "Charging · full in " + t : "Charging"
    if (states.indexOf("discharging") >= 0)
        return t !== "" ? "On battery · " + t + " left" : "On battery"
    if (states.every(function (s) { return s === "full" }))
        return "Fully charged"
    if (states.indexOf("not-charging") >= 0 && isObject(power) && power.onAc === true)
        return "Plugged in, not charging"
    return "Battery status unknown"
}

function summary(power) {
    var list = batteries(power)
    if (list.length === 0)
        return { hasBattery: false, percent: 0, charging: false, band: "normal", statusText: "" }
    var raw = isNumber(power.combinedPercent) ? power.combinedPercent : list[0].percent
    var percent = clampPercent(raw)
    var charging = list.some(function (b) { return stateOf(b) === "charging" })
    return {
        hasBattery: true,
        percent: percent,
        charging: charging,
        band: bandFor(percent, charging),
        statusText: statusLine(list, power, list[0].minutesRemaining)
    }
}

function stateText(state) {
    return typeof state === "string" && STATE_WORDS.hasOwnProperty(state) ? STATE_WORDS[state] : "Unknown"
}

function batteryRows(power) {
    return batteries(power).map(function (b, i) {
        return { label: "Battery " + (i + 1), percent: clampPercent(b.percent), stateText: stateText(b.state) }
    })
}

function sourceText(power) {
    var onAc = isObject(power) ? power.onAc : null
    return onAc === true ? "AC adapter" : (onAc === false ? "Battery" : "Unknown")
}

// Message that replaces the summary and list; "" when a battery exists.
function emptyText(power) {
    if (!isObject(power))
        return "Power information is not available. Is nova-status running?"
    if (batteries(power).length > 0 && power.available !== false)
        return ""
    return power.onAc === true ? "No battery — running on mains power" : "No battery detected"
}

function profileSupported(profile) {
    return isObject(profile) && profile.available !== false
        && Array.isArray(profile.choices) && profile.choices.length > 0
}

function profileChoices(profile) {
    if (!profileSupported(profile))
        return []
    return PROFILE_ORDER.filter(function (p) { return profile.choices.indexOf(p.name) >= 0 })
        .map(function (p) { return { name: p.name, label: p.label, active: profile.active === p.name } })
}
