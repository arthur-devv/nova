.pragma library
// Nova colour roles and scaling (CR-007): pure logic shared by NovaColors.qml
// and NovaScale.qml.  Mirrors home/.local/lib/nova/novatheme.py step by step so
// both give identical results.  No I/O here: callers pass file text in.

var MAX_FILE_CHARS = 256 * 1024
var DARK_LUMINANCE = 0.18
var MIN_FONT = 11

var PALETTE_KEYS = [
    "base", "mantle", "crust", "text", "subtext0", "subtext1",
    "surface0", "surface1", "surface2", "overlay0", "overlay1", "overlay2",
    "blue", "sapphire", "peach", "green", "red", "mauve", "pink",
    "yellow", "maroon", "teal"
]

// Built-in copy of the shipped aurora-theme.json.
var BUILTIN_THEME = {
    "base": "#23262e",
    "mantle": "#1b1e25",
    "crust": "#16181e",
    "text": "#eef0f6",
    "subtext0": "#c2c7d3",
    "subtext1": "#9fa6b5",
    "surface0": "#2c3039",
    "surface1": "#353a45",
    "surface2": "#454b59",
    "overlay0": "#aab0c0",
    "overlay1": "#c2c6d2",
    "overlay2": "#d6dae6",
    "blue": "#9db2e0",
    "sapphire": "#c9d6f5",
    "peach": "#d9b088",
    "green": "#7fc9a6",
    "red": "#e08f9b",
    "mauve": "#b4a0e0",
    "pink": "#c0a4c4",
    "yellow": "#dcb674",
    "maroon": "#cf8a96",
    "teal": "#84bfc4",
    "tokens": {
        "radiusControl": 10,
        "radiusCard": 12,
        "radiusPanel": 20,
        "spaceUnit": 4,
        "spaceSmall": 8,
        "spaceMedium": 16,
        "spaceLarge": 24,
        "typeDetail": 13,
        "typeBody": 15,
        "typeSection": 17,
        "typeTitle": 22,
        "iconSmall": 18,
        "iconNavigation": 20,
        "iconApplication": 32,
        "motionFast": 140,
        "motionPanel": 190,
        "motionExit": 120,
        "controlHeight": 44,
        "disabledOpacity": 0.6,
        "panelOpacity": 0.96,
        "barOpacity": 0.94,
        "shadowBlur": 0.65,
        "shadowOpacity": 0.28,
        "shadowOffset": 6,
        "applicationFontPoints": 10
    },
    "contrast": {
        "base": "#0b0d11",
        "subtext0": "#dfe3ec",
        "subtext1": "#c7ccd9",
        "outline": "#828a9c"
    },
    "roles": {
        "ethernet": "green",
        "network": "blue",
        "bluetooth": "blue",
        "quiet": "mauve",
        "awake": "yellow",
        "brightness": "yellow",
        "sound": "mauve",
        "calendar": "peach",
        "notifications": "yellow",
        "appearance": "mauve",
        "reading": "green",
        "power": "red"
    }
}

var ROLE_SOURCES = [
    ["background", "base"], ["surface", "surface0"],
    ["surfaceRaised", "surface1"], ["surfaceSunken", "mantle"],
    ["border", "surface2"], ["focusRing", "blue"],
    ["textPrimary", "text"], ["textSecondary", "subtext0"],
    ["textMuted", "subtext1"], ["accent", "blue"]
]
var STATUS_SOURCES = [
    ["success", "green"], ["warning", "yellow"],
    ["danger", "red"], ["info", "sapphire"]
]
var ROLE_NAMES = [
    "background", "surface", "surfaceRaised", "surfaceSunken", "border",
    "focusRing", "textPrimary", "textSecondary", "textMuted", "accent",
    "onAccent", "success", "warning", "danger", "info", "scrim"
]
// [role, normal minimum, high-contrast minimum]; null = not checked
var CONTRAST_RULES = [
    ["textPrimary", 7.0, 7.0],
    ["textSecondary", 4.5, 7.0],
    ["textMuted", 3.0, 4.5],
    ["border", null, 3.0],
    ["focusRing", null, 3.0]
]
var DENSITY_FACTORS = { "compact": 0.875, "comfortable": 1.0, "spacious": 1.125 }

var HEX = /^#[0-9a-fA-F]{6}$/
var HEX_ANY = /^#([0-9a-fA-F]{2})?[0-9a-fA-F]{6}$/

function has(obj, key) {
    return Object.prototype.hasOwnProperty.call(obj, key)
}

function isObject(v) {
    return v !== null && typeof v === "object" && !Array.isArray(v)
}

function number(v) {
    return (typeof v === "number" && isFinite(v)) ? v : null
}

function roundHalfUp(x) {
    return Math.floor(x + 0.5)
}

// ------------------------------------------------------------ colour maths

function rgb(colour) {
    if (typeof colour !== "string" || !HEX_ANY.test(colour))
        throw new Error("not a colour: " + colour)
    var h = colour.slice(-6)
    return [parseInt(h.slice(0, 2), 16), parseInt(h.slice(2, 4), 16), parseInt(h.slice(4, 6), 16)]
}

function hex2(v) {
    var s = v.toString(16)
    return s.length < 2 ? "0" + s : s
}

function toHex(r, g, b) {
    return "#" + hex2(r) + hex2(g) + hex2(b)
}

function luminance(colour) {
    function lin(v) {
        v /= 255.0
        return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
    }
    var c = rgb(colour)
    return 0.2126 * lin(c[0]) + 0.7152 * lin(c[1]) + 0.0722 * lin(c[2])
}

function contrastRatio(a, b) {
    var la = luminance(a), lb = luminance(b)
    var hi = la >= lb ? la : lb
    var lo = la >= lb ? lb : la
    return (hi + 0.05) / (lo + 0.05)
}

function mix(a, b, t) {
    var ca = rgb(a), cb = rgb(b)
    t = Math.min(1.0, Math.max(0.0, Number(t)))
    var out = []
    for (var i = 0; i < 3; i++)
        out.push(roundHalfUp(ca[i] + (cb[i] - ca[i]) * t))
    return toHex(out[0], out[1], out[2])
}

// Exact integer version of mix(a, b, k / 20) used by the contrast search.
function mixSteps(a, b, k) {
    var ca = rgb(a), cb = rgb(b), out = []
    for (var i = 0; i < 3; i++) {
        var num = ca[i] * (20 - k) + cb[i] * k
        out.push(Math.floor((2 * num + 20) / 40))
    }
    return toHex(out[0], out[1], out[2])
}

function alpha(colour, a) {
    a = Math.min(1.0, Math.max(0.0, Number(a)))
    var c = rgb(colour)
    return "#" + hex2(roundHalfUp(a * 255)) + hex2(c[0]) + hex2(c[1]) + hex2(c[2])
}

// ------------------------------------------------------------- file input

function parseJson(text) {
    if (typeof text !== "string")
        return { data: null, problem: "cannot read file" }
    if (text.length > MAX_FILE_CHARS)
        return { data: null, problem: "file is larger than 256 KiB" }
    try {
        return { data: JSON.parse(text), problem: null }
    } catch (e) {
        return { data: null, problem: "not valid JSON" }
    }
}

function paletteProblems(data) {
    if (!isObject(data))
        return ["top level is not an object"]
    var problems = []
    for (var i = 0; i < PALETTE_KEYS.length; i++) {
        var key = PALETTE_KEYS[i]
        if (!has(data, key))
            problems.push("missing palette entry: " + key)
        else if (typeof data[key] !== "string" || !HEX.test(data[key]))
            problems.push("palette entry " + key + " is not #rrggbb")
    }
    return problems
}

function paletteOnly(data) {
    var out = {}
    for (var i = 0; i < PALETTE_KEYS.length; i++)
        out[PALETTE_KEYS[i]] = data[PALETTE_KEYS[i]].toLowerCase()
    return out
}

// Theme from file text (null = unreadable).  Returns {theme, warning}.
function loadTheme(text) {
    var parsed = parseJson(text)
    var problems = parsed.problem ? [parsed.problem] : paletteProblems(parsed.data)
    if (problems.length > 0)
        return { theme: JSON.parse(JSON.stringify(BUILTIN_THEME)),
                 warning: "theme file unusable (" + problems[0] + "); using built-in values" }
    var data = parsed.data
    var theme = paletteOnly(data)
    var sections = ["tokens", "contrast", "roles"]
    for (var i = 0; i < sections.length; i++)
        theme[sections[i]] = isObject(data[sections[i]]) ? data[sections[i]] : {}
    return { theme: theme, warning: "" }
}

// Override from file text; null text = no file (no warning).  {palette, warning}.
function loadOverride(text) {
    if (text === null || text === undefined)
        return { palette: null, warning: "" }
    var parsed = parseJson(text)
    var problems = parsed.problem ? [parsed.problem] : paletteProblems(parsed.data)
    if (problems.length > 0)
        return { palette: null, warning: "override palette ignored (" + problems[0] + ")" }
    return { palette: paletteOnly(parsed.data), warning: "" }
}

// Settings from file text; {} if missing or unusable.  Returns the `interface` section.
function loadInterface(text) {
    if (text === null || text === undefined)
        return {}
    var parsed = parseJson(text)
    if (!isObject(parsed.data) || !isObject(parsed.data["interface"]))
        return {}
    return parsed.data["interface"]
}

// ------------------------------------------------------------ colour roles

function passes(colour, backgrounds, minimum) {
    for (var i = 0; i < backgrounds.length; i++)
        if (contrastRatio(colour, backgrounds[i]) < minimum)
            return false
    return true
}

function ensureContrast(colour, backgrounds, target, minimum) {
    if (passes(colour, backgrounds, minimum))
        return colour
    for (var step = 1; step <= 20; step++) {
        var candidate = mixSteps(colour, target, step)
        if (passes(candidate, backgrounds, minimum))
            return candidate
    }
    return target
}

function onAccent(accent) {
    var black = contrastRatio(accent, "#000000")
    var white = contrastRatio(accent, "#ffffff")
    return white > black ? "#ffffff" : "#000000"
}

// The desktop opts into this palette. Keep saved themes and status colours intact.
function isOnyx(path, highContrast) {
    if (highContrast) return false
    return /(?:^|\/)(?:nova-)?onyx(?:-\d+x\d+)?\.png$/i.test(path)
}

function onyxPalette(base) {
    return Object.assign({}, base, {
        base: "#101010", mantle: "#151515", crust: "#090909",
        surface0: "#222222", surface1: "#303030", surface2: "#484848",
        text: "#eeeeee", subtext0: "#c5c5c5", subtext1: "#ababab",
        overlay0: "#999999", overlay1: "#bbbbbb", overlay2: "#dddddd",
        blue: BUILTIN_THEME.blue, sapphire: "#ededed", mauve: "#bcbcbc",
        pink: "#d9d9d9", teal: "#b4b4b4", maroon: "#c4c4c4"
    })
}

// theme: from loadTheme().theme; override: palette or null;
// iface: `interface` settings section; highContrast: caller flag.
function resolveFull(theme, override, iface, highContrast) {
    var colours = {}
    var base = override ? override : paletteOnly(theme)
    for (var k = 0; k < PALETTE_KEYS.length; k++)
        colours[PALETTE_KEYS[k]] = base[PALETTE_KEYS[k]]
    var hc = highContrast === true || (isObject(iface) && iface.highContrast === true)
    if (hc) {
        for (var name in theme.contrast) {
            var value = theme.contrast[name]
            if (PALETTE_KEYS.indexOf(name) >= 0 && typeof value === "string" && HEX.test(value))
                colours[name] = value.toLowerCase()
        }
    }

    var roles = {}
    var i
    for (i = 0; i < ROLE_SOURCES.length; i++)
        roles[ROLE_SOURCES[i][0]] = colours[ROLE_SOURCES[i][1]]
    roles.onAccent = onAccent(roles.accent)
    for (i = 0; i < STATUS_SOURCES.length; i++)
        roles[STATUS_SOURCES[i][0]] = colours[STATUS_SOURCES[i][1]]
    roles.scrim = alpha(colours.crust, 0.6)

    var backgrounds = [roles.background, roles.surface]
    var target = luminance(roles.background) < DARK_LUMINANCE ? "#ffffff" : "#000000"
    var adjusted = []
    for (i = 0; i < CONTRAST_RULES.length; i++) {
        var rule = CONTRAST_RULES[i]
        var minimum = hc ? rule[2] : rule[1]
        if (minimum === null)
            continue
        var fixed = ensureContrast(roles[rule[0]], backgrounds, target, minimum)
        if (fixed !== roles[rule[0]]) {
            roles[rule[0]] = fixed
            adjusted.push(rule[0])
        }
    }
    var ordered = {}
    for (i = 0; i < ROLE_NAMES.length; i++)
        ordered[ROLE_NAMES[i]] = roles[ROLE_NAMES[i]]
    return { roles: ordered, adjusted: adjusted, palette: colours, highContrast: hc }
}

function feature(name, theme, full) {
    var entry = (typeof name === "string" && isObject(theme.roles) && has(theme.roles, name))
        ? theme.roles[name] : null
    if (typeof entry === "string" && PALETTE_KEYS.indexOf(entry) >= 0)
        return full.palette[entry]
    return full.roles.textSecondary
}

// ----------------------------------------------------------------- scaling

function clampTextScale(v) {
    v = number(v)
    if (v === null)
        return 1.0
    return Math.min(2.0, Math.max(0.8, v))
}

function interfaceScale(iface) {
    var v = number(iface.scale)
    if (v === null || v < 0.5 || v > 3.0)
        return 1.0
    return v
}

// Scaling parameters.  Explicit arguments that differ from their defaults
// (textScale 1.0, density "comfortable", reducedMotion false) win over the
// values stored under `interface` in the settings file.
function scaleParams(iface, textScale, density, reducedMotion) {
    if (!isObject(iface))
        iface = {}
    if (number(textScale) === null || textScale === 1.0)
        textScale = has(iface, "textScale") ? iface.textScale : 1.0
    if (density === "comfortable" || density === null || density === undefined)
        density = has(iface, "density") ? iface.density : "comfortable"
    if (!reducedMotion)
        reducedMotion = iface.reducedMotion === true
    var d = (typeof density === "string" && has(DENSITY_FACTORS, density))
        ? DENSITY_FACTORS[density] : 1.0
    return { factor: interfaceScale(iface) * d,
             textScale: clampTextScale(textScale),
             reducedMotion: reducedMotion === true }
}

function px(p, n) {
    n = number(n)
    if (n === null)
        return 0
    var v = roundHalfUp(n * p.factor)
    return n > 0 ? Math.max(1, v) : v
}

function font(p, n) {
    n = number(n)
    var v = roundHalfUp((n === null ? 0 : n) * p.factor * p.textScale)
    return Math.max(MIN_FONT, v)
}

// Numeric token for "control" or "radiusControl"; null if unknown.
function tokenValue(tokens, kind, name) {
    if (typeof name !== "string" || name.length === 0 || !isObject(tokens))
        return null
    var candidates = [kind + name.charAt(0).toUpperCase() + name.slice(1)]
    if (name.indexOf(kind) === 0)
        candidates.push(name)
    for (var i = 0; i < candidates.length; i++) {
        if (has(tokens, candidates[i])) {
            var v = number(tokens[candidates[i]])
            if (v !== null)
                return v
        }
    }
    return null
}

// Scaled token, or null when the token name is unknown.
function scaledToken(p, tokens, kind, name) {
    var v = tokenValue(tokens, kind, name)
    if (v === null)
        return null
    if (kind === "type")
        return font(p, v)
    if (kind === "motion")
        return p.reducedMotion ? 0 : roundHalfUp(v)
    return px(p, v)
}
