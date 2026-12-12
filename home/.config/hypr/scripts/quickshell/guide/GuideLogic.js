.pragma library
.import "../settings/SettingsEditorLogic.js" as Editor

// Pure helpers for the Guide panel (CR-027 B7). Every function accepts bad
// input without throwing.

var GROUPS = ["Apps & panels", "Windows", "Workspaces", "Mouse", "Session", "Media", "Other"]
var PAGES = ["welcome", "keys", "updates"]
var WINDOW_ACTIONS = ["killactive", "togglefloating", "fullscreen", "pin", "movefocus",
    "movewindow", "swapwindow", "resizeactive", "centerwindow", "pseudo", "togglesplit"]
var TERMINALS = ["kitty", "foot", "alacritty", "wezterm", "ghostty"]
var MAX_ERROR = 200

function isObject(v) { return v !== null && typeof v === "object" && !Array.isArray(v) }
function str(v) { return typeof v === "string" ? v : "" }

function words(text) { return str(text).trim().split(/\s+/).filter(function (w) { return w !== "" }) }
function program(binding) {
    return binding.action === "exec" ? (words(binding.argument)[0] || "") : ""
}

function groupOf(binding) {
    if (!isObject(binding)) return "Other"
    var action = str(binding.action), key = str(binding.key), prog = program(binding)
    var flags = Array.isArray(binding.flags) ? binding.flags : []
    if (flags.indexOf("mouse") >= 0) return "Mouse"
    if (key.indexOf("XF86") === 0) return "Media"
    if (action === "exit" || (action === "exec" && (prog === "nova-lock" || prog === "nova-screenshot")))
        return "Session"
    if (action.indexOf("workspace") >= 0) return "Workspaces"
    if (WINDOW_ACTIONS.indexOf(action) >= 0) return "Windows"
    if (action === "exec") return "Apps & panels"
    return "Other"
}

function rowFor(binding, mainModifier) {
    return { keys: Editor.keysText(binding, mainModifier), description: Editor.describe(binding),
             group: groupOf(binding) }
}

// Ordered groups (empty ones left out) holding {keys, description, group} rows.
function groupBindings(list, mainModifier) {
    var items = Array.isArray(list) ? list : []
    var buckets = {}
    GROUPS.forEach(function (g) { buckets[g] = [] })
    items.forEach(function (b) {
        if (!isObject(b)) return
        var r = rowFor(b, mainModifier)
        buckets[r.group].push(r)
    })
    return GROUPS.filter(function (g) { return buckets[g].length > 0 })
        .map(function (g) { return { name: g, rows: buckets[g] } })
}

function isPanelCommand(binding, verbs, panel) {
    if (binding.action !== "exec") return false
    var w = words(binding.argument)
    return w.length === 4 && w[0] === "nova" && w[1] === "panel" && verbs.indexOf(w[2]) >= 0 && w[3] === panel
}

function firstKeys(list, mainModifier) {
    var items = (Array.isArray(list) ? list : []).filter(isObject)
    var verbs = ["toggle", "open"]
    var wanted = [
        ["Open a terminal", function (b) { return b.action === "exec" && TERMINALS.indexOf(program(b)) >= 0 }],
        ["Search and launch", function (b) { return isPanelCommand(b, verbs, "applauncher") }],
        ["Close the window", function (b) { return b.action === "killactive" }],
        ["Lock the screen", function (b) { return b.action === "exec" && program(b) === "nova-lock" }],
        ["Settings", function (b) { return isPanelCommand(b, verbs, "settings") }],
        ["Screenshot", function (b) { return b.action === "exec" && program(b) === "nova-screenshot" }]
    ]
    var out = []
    wanted.forEach(function (w) {
        for (var i = 0; i < items.length; i++) {
            if (w[1](items[i])) {
                out.push({ label: w[0], keys: Editor.keysText(items[i], mainModifier) })
                return
            }
        }
    })
    return out
}

// Rows are {keys, description}; matches either, ignoring case.
function filterRows(rows, text) {
    var items = Array.isArray(rows) ? rows : []
    var needle = str(text).trim().toLowerCase()
    if (needle === "") return items.slice()
    return items.filter(function (r) {
        return isObject(r) && (str(r.keys).toLowerCase().indexOf(needle) >= 0
            || str(r.description).toLowerCase().indexOf(needle) >= 0)
    })
}

function errorText(text) {
    var one = str(text).replace(/\r\n|\r|\n/g, " ")
    return one.length > MAX_ERROR ? one.slice(0, MAX_ERROR - 1) + "…" : one
}

function updateMessage(obj) {
    var base = "Could not check for updates."
    if (!isObject(obj)) return base
    if (typeof obj.error === "string" && obj.error !== "") return base + " " + errorText(obj.error)
    if (obj.error !== undefined && obj.error !== null && typeof obj.error !== "string") return base
    if (obj.enabled === false)
        return "Update checks are off. Choose an update source in Settings → General."
    var installed = typeof obj.installed === "string" && obj.installed !== "" ? obj.installed : "unknown"
    if (obj.update === true && typeof obj.latest === "string" && obj.latest !== "")
        return "Nova " + obj.latest + " is available (you have " + installed + ")."
    return "You have the latest version (" + installed + ")."
}

function normalisePage(v) { return PAGES.indexOf(v) >= 0 ? v : "welcome" }
