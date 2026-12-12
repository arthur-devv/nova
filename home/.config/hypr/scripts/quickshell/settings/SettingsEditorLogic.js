.pragma library

// Pure helpers for the settings editor (CR-020 B10). No I/O; every function
// tolerates bad input and returns a safe value instead of throwing.

var LAYOUT_RE = /^[a-z]{2,8}(\([a-z0-9_-]+\))?$/
var OPTION_RE = /^[a-z0-9_]+:[a-z0-9_]+$/
var ACTION_RE = /^[a-z][a-z0-9_]*$/
var MAIN_MODIFIERS = ["SUPER", "ALT", "CTRL"]
var BIND_MODIFIERS = ["MAIN", "SUPER", "ALT", "CTRL", "SHIFT"]
var FLAGS = ["repeat", "locked", "release", "mouse", "nonConsuming"]
var CHANNELS = ["stable", "testing"]
var SCALES = [1, 1.25, 1.5, 1.75, 2]
var MAX = { layouts: 8, bindings: 500, startup: 100, monitors: 16, argument: 1024, command: 4096, key: 64 }

function isObject(v) { return v !== null && typeof v === "object" && !Array.isArray(v) }
function isInt(v) { return typeof v === "number" && isFinite(v) && Math.floor(v) === v }
function isNum(v) { return typeof v === "number" && isFinite(v) }
function list(v) { return Array.isArray(v) ? v : [] }

function clone(v) {
    try { return JSON.parse(JSON.stringify(v)) } catch (e) { return null }
}

function equal(a, b) {
    if (a === b) return true
    if (typeof a !== typeof b || a === null || b === null || typeof a !== "object") return false
    if (Array.isArray(a) !== Array.isArray(b)) return false
    var ka = Object.keys(a), kb = Object.keys(b)
    if (ka.length !== kb.length) return false
    for (var i = 0; i < ka.length; i++) {
        if (!Object.prototype.hasOwnProperty.call(b, ka[i])) return false
        if (!equal(a[ka[i]], b[ka[i]])) return false
    }
    return true
}

function normaliseTab(value) {
    var n = -1
    if (typeof value === "number") n = value
    else if (typeof value === "string" && /^[0-4]$/.test(value)) n = Number(value)
    if (!isInt(n) || n < 0 || n > 4 || n === 1) return 0
    return n
}

// ---- keys and descriptions
var MOD_NAMES = { SUPER: "Super", ALT: "Alt", CTRL: "Ctrl", SHIFT: "Shift" }
var MOD_ORDER = ["SUPER", "CTRL", "ALT", "SHIFT"]

function mainOf(main) { return MAIN_MODIFIERS.indexOf(main) >= 0 ? main : "SUPER" }

function resolvedModifiers(binding, mainModifier) {
    var main = mainOf(mainModifier), set = {}
    var mods = isObject(binding) ? list(binding.modifiers) : []
    for (var i = 0; i < mods.length; i++) {
        var m = mods[i] === "MAIN" ? main : mods[i]
        if (MOD_ORDER.indexOf(m) >= 0) set[m] = true
    }
    return MOD_ORDER.filter(function (m) { return set[m] })
}

function keysText(binding, mainModifier) {
    if (!isObject(binding)) return ""
    var parts = resolvedModifiers(binding, mainModifier).map(function (m) { return MOD_NAMES[m] })
    var key = typeof binding.key === "string" ? binding.key : ""
    if (key !== "") parts.push(key.length === 1 ? key.toUpperCase() : key)
    return parts.join(" + ")
}

function describe(binding) {
    if (!isObject(binding)) return ""
    var action = typeof binding.action === "string" ? binding.action : ""
    var arg = typeof binding.argument === "string" ? binding.argument : ""
    return arg === "" ? action : action + " " + arg
}

function conflicts(bindings, mainModifier) {
    var seen = {}, out = {}
    var items = list(bindings)
    for (var i = 0; i < items.length; i++) {
        var b = items[i]
        if (!isObject(b) || typeof b.key !== "string" || b.key === "") continue
        var id = resolvedModifiers(b, mainModifier).join("+") + "|" + b.key
        if (seen[id] === undefined) seen[id] = [i]
        else seen[id].push(i)
    }
    for (var k in seen)
        if (seen[k].length > 1)
            for (var j = 0; j < seen[k].length; j++) out[seen[k][j]] = true
    return out
}

function conflictIndices(bindings, mainModifier) {
    return Object.keys(conflicts(bindings, mainModifier)).map(Number).sort(function (a, b) { return a - b })
}

// ---- validators: return "" when valid, otherwise a short message
function validateLayout(v) {
    if (typeof v !== "string" || !LAYOUT_RE.test(v)) return "Use a layout name such as us, de or ch(fr)"
    return ""
}

function validateOption(v) {
    if (typeof v !== "string" || !OPTION_RE.test(v)) return "Use the form group:option, for example caps:escape"
    return ""
}

function validateKey(v) {
    if (typeof v !== "string" || v === "") return "A key is required"
    if (/\s/.test(v)) return "A key cannot contain spaces"
    if (v.length > MAX.key) return "At most 64 characters"
    return ""
}

function validateAction(v) {
    if (typeof v !== "string" || !ACTION_RE.test(v)) return "Choose an action"
    return ""
}

function validateArgument(v) {
    if (typeof v !== "string") return "Not text"
    if (/[\n\r\u0000]/.test(v)) return "No line breaks"
    if (v.length > MAX.argument) return "At most 1024 characters"
    return ""
}

function validateCommand(v) {
    if (typeof v !== "string" || v.trim() === "") return "A command is required"
    if (/[\n\r\u0000]/.test(v)) return "No line breaks"
    if (v.length > MAX.command) return "At most 4096 characters"
    return ""
}

function validateWorkspaceCount(v) {
    return isInt(v) && v >= 1 && v <= 20 ? "" : "Whole number from 1 to 20"
}

function validateScale(v) {
    return isNum(v) && v >= 0.5 && v <= 3 ? "" : "Number from 0.5 to 3"
}

function validateFolder(v) {
    if (typeof v !== "string" || v.indexOf("\u0000") >= 0) return "Not a valid folder"
    if (v.charAt(0) === "/" || v.indexOf("~/") === 0) return ""
    return "Use an absolute path or one starting with ~/"
}

function validateChannel(v) { return CHANNELS.indexOf(v) >= 0 ? "" : "Choose stable or testing" }

function validateSource(v) { return typeof v === "string" ? "" : "Not text" }

function validateMonitor(m) {
    if (!isObject(m)) return "Not a monitor entry"
    var match = m.match
    if (!isObject(match)) return "A name or description is required"
    var n = typeof match.name === "string" ? match.name : null
    var d = typeof match.description === "string" ? match.description : null
    if ((n === null) === (d === null)) return "Give exactly one of name or description"
    if ((n !== null ? n : d).trim() === "") return "A name or description is required"
    if (m.mode !== undefined && m.mode !== "preferred") {
        var o = m.mode
        if (!isObject(o) || !isInt(o.width) || !isInt(o.height) || o.width < 1 || o.width > 16384
            || o.height < 1 || o.height > 16384 || !isNum(o.refresh) || o.refresh < 1 || o.refresh > 1000)
            return "Mode: width and height 1–16384, refresh 1–1000"
    }
    if (m.position !== undefined && m.position !== "auto") {
        if (!isObject(m.position) || !isInt(m.position.x) || !isInt(m.position.y))
            return "Position needs whole numbers"
    }
    if (m.scale !== undefined && !(isNum(m.scale) && m.scale >= 0.25 && m.scale <= 4)) return "Scale from 0.25 to 4"
    if (m.transform !== undefined && !(isInt(m.transform) && m.transform >= 0 && m.transform <= 7))
        return "Transform from 0 to 7"
    return ""
}

function validateBinding(b) {
    if (!isObject(b)) return "Not a binding"
    return validateKey(b.key) || validateAction(b.action) || validateArgument(b.argument === undefined ? "" : b.argument)
}

// ---- list helpers (return new arrays; the input is never changed)
function moveItem(arr, from, to) {
    var a = list(arr).slice()
    if (!isInt(from) || !isInt(to) || from < 0 || to < 0 || from >= a.length || to >= a.length) return a
    var item = a.splice(from, 1)[0]
    a.splice(to, 0, item)
    return a
}
function moveUp(arr, i) { return moveItem(arr, i, i - 1) }
function moveDown(arr, i) { return moveItem(arr, i, i + 1) }
function removeAt(arr, i) {
    var a = list(arr).slice()
    if (isInt(i) && i >= 0 && i < a.length) a.splice(i, 1)
    return a
}
function insertAt(arr, i, item) {
    var a = list(arr).slice()
    a.splice(isInt(i) && i >= 0 && i <= a.length ? i : a.length, 0, item)
    return a
}

// Scale choices: the fixed set plus the current value when different.
function scaleChoices(current) {
    var c = SCALES.slice()
    if (isNum(current) && c.indexOf(current) < 0) {
        c.push(current)
        c.sort(function (a, b) { return a - b })
    }
    return c
}

// Case-insensitive filter on readable keys and description; returns indices.
function filterBindings(bindings, mainModifier, text) {
    var q = typeof text === "string" ? text.trim().toLowerCase() : ""
    var out = [], items = list(bindings)
    for (var i = 0; i < items.length; i++) {
        if (q === "" || (keysText(items[i], mainModifier) + " " + describe(items[i])).toLowerCase().indexOf(q) >= 0)
            out.push(i)
    }
    return out
}

function newBinding() { return { modifiers: ["MAIN"], key: "", action: "exec", argument: "", flags: [] } }
function newStartup() { return { command: "", shell: false } }
function newMonitor() {
    return { match: { name: "" }, mode: "preferred", position: "auto", scale: 1, transform: 0, enabled: true }
}

// Every inline error in a draft, as {path, message}; empty means savable.
function draftErrors(d) {
    var errs = []
    function add(path, msg) { if (msg) errs.push({ path: path, message: msg }) }
    if (!isObject(d)) return [{ path: "", message: "No settings loaded" }]
    var g = isObject(d.general) ? d.general : {}
    add("general.workspaceCount", validateWorkspaceCount(g.workspaceCount))
    add("interface.scale", validateScale((isObject(d.interface) ? d.interface : {}).scale))
    add("wallpaper.folder", validateFolder((isObject(d.wallpaper) ? d.wallpaper : {}).folder))
    var u = isObject(d.updates) ? d.updates : {}
    add("updates.channel", validateChannel(u.channel))
    add("updates.source", validateSource(u.source))
    var k = isObject(d.keyboard) ? d.keyboard : {}
    var layouts = list(k.layouts)
    if (layouts.length < 1) add("keyboard.layouts", "At least one layout is required")
    if (layouts.length > MAX.layouts) add("keyboard.layouts", "At most 8 layouts")
    layouts.forEach(function (l, i) { add("keyboard.layouts." + i, validateLayout(l)) })
    list(k.options).forEach(function (o, i) { add("keyboard.options." + i, validateOption(o)) })
    var kb = isObject(d.keybindings) ? d.keybindings : {}
    add("keybindings.mainModifier", MAIN_MODIFIERS.indexOf(kb.mainModifier) >= 0 ? "" : "Choose Super, Alt or Ctrl")
    var bl = list(kb.list)
    if (bl.length > MAX.bindings) add("keybindings.list", "At most 500 bindings")
    bl.forEach(function (b, i) { add("keybindings.list." + i, validateBinding(b)) })
    conflictIndices(bl, kb.mainModifier).forEach(function (i) { add("keybindings.list." + i, "Conflicts with another binding") })
    var st = list(d.startup)
    if (st.length > MAX.startup) add("startup", "At most 100 entries")
    st.forEach(function (s, i) { add("startup." + i + ".command", validateCommand(isObject(s) ? s.command : null)) })
    var ms = list(d.monitors)
    if (ms.length > MAX.monitors) add("monitors", "At most 16 monitors")
    ms.forEach(function (m, i) { add("monitors." + i, validateMonitor(m)) })
    return errs
}

// Readable names for the diagnostics pointer ("/keyboard/layouts/0").
function pointerText(p) {
    if (typeof p !== "string" || p === "") return "settings"
    return p.replace(/^\//, "").replace(/~1/g, "/").replace(/~0/g, "~").split("/").join(" › ")
}
