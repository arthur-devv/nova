.pragma library
.import "../AuroraCatalog.js" as Catalog
.import "LauncherSearch.js" as LauncherSearch
.import "../settings/SettingsSearch.js" as SettingsSearch

// Pure row building and activation decisions for the launcher (CR-017 B5/B6).
// Nothing here starts a process; Launcher.qml carries out what these return.

var CATEGORIES = [
    {name: "Network", detail: "Wi-Fi, Ethernet and VPN connections", words: "wifi wireless internet connection vpn online", panel: "network"},
    {name: "Bluetooth", detail: "Pair and manage nearby devices", words: "wireless headphones speaker mouse keyboard pairing", panel: "bluetooth"},
    {name: "Sound", detail: "Volume, outputs and microphones", words: "audio speakers headphones microphone mute volume", panel: "volume"},
    {name: "Displays", detail: "Monitors, resolution and layout", words: "screen monitor resolution refresh brightness scale", panel: "monitors"},
    {name: "Notifications", detail: "Alerts, banners and Do Not Disturb", words: "alerts quiet focus mute banner popups", panel: "notifications"},
    {name: "Wallpapers", detail: "Choose a Nova wallpaper", words: "desktop background orbit tide ember charcoal onyx midnight black", panel: "wallpaper"},
    {name: "Appearance", detail: "Theme, colours, fonts and wallpaper", words: "theme dark light colors fonts wallpaper accent look motion contrast", panel: "settings", key: "appearance"},
    {name: "Clipboard", detail: "Copied text and images", words: "copy paste history snippets", panel: "clipboard"}
];

function lower(value) { return String(value === undefined || value === null ? "" : value).toLowerCase(); }

function isBoundary(ch) { return /[\s\-_.,:;()\[\]\/]/.test(ch); }

// 0 = name prefix, 1 = word start in the name, 2 = any other match, -1 = none.
function matchScore(name, text, others) {
    const n = lower(name), q = lower(text);
    if (!q) return 0;
    if (n.startsWith(q)) return 0;
    for (let at = n.indexOf(q); at >= 0; at = n.indexOf(q, at + 1))
        if (isBoundary(n.charAt(at - 1))) return 1;
    if (n.includes(q)) return 2;
    return (others || []).some(value => lower(value).includes(q)) ? 2 : -1;
}

function appRows(apps, text) {
    const rows = [], seen = {};
    (apps || []).forEach(app => {
        if (!app || typeof app.name !== "string" || typeof app.appId !== "string" || seen[app.appId]) return;
        const others = [app.genericName, app.comment].concat(app.keywords || [], app.categories || []);
        const score = matchScore(app.name, text, others);
        const initials = lower(app.name).split(/[\s-]+/).map(w => w[0]).join("");
        if (score < 0 && !(text.length >= 2 && initials === lower(text))) return;
        seen[app.appId] = true;
        rows.push({name: app.name, appId: app.appId, exec: String(app.exec || ""),
            subtitle: String(app.genericName || app.comment || ""), sectionLabel: "Apps",
            score: score < 0 ? 1 : score, icon: String(app.icon || ""), terminal: app.terminal === true});
    });
    return rows;
}

function windowRows(windows, text) {
    const rows = [];
    (windows || []).forEach(w => {
        if (!w || !w.address) return;
        const score = matchScore(w.title, text, [w.app]);
        if (score < 0) return;
        rows.push({name: String(w.title || w.app || "Window"), appId: "window:" + w.address, exec: "",
            subtitle: String(w.app || ""), sectionLabel: "Windows", score: score,
            icon: lower(w.app)});
    });
    return rows;
}

function settingRows(text) {
    const q = lower(text);
    const extra = Catalog.settings.filter(c => c.key !== "overview" && !CATEGORIES.some(d => d.name === c.name));
    return SettingsSearch.results(CATEGORIES.concat(extra), text).map(c => ({
        name: c.name, appId: "setting:" + (c.panel || "settings:" + c.key), exec: c.key || "", subtitle: c.detail,
        sectionLabel: "Settings", score: !q ? 3 : lower(c.name).startsWith(q) ? 1 : 2
    }));
}

function runRows(intent) {
    if (intent.category !== "Terminal" || !intent.text) return [];
    return [{name: "Open a terminal and run: " + intent.text, appId: "nova-run", exec: intent.text,
        subtitle: "Enter to run in a terminal", sectionLabel: "Terminal", score: 0}];
}

// Keep only well-formed back-end rows, with every text field a string.
function cleanBackendRows(rows) {
    if (!Array.isArray(rows)) return [];
    return rows.filter(r => r && typeof r === "object" && typeof r.name === "string" && typeof r.appId === "string")
        .map(r => ({name: r.name, appId: r.appId, exec: String(r.exec || ""), subtitle: String(r.subtitle || ""),
            icon: String(r.icon || ""), sectionLabel: String(r.sectionLabel || ""), score: typeof r.score === "number" ? r.score : 1000}));
}

function buildRows(query, apps, windows, backendRows) {
    const intent = LauncherSearch.parse(query);
    return [].concat(appRows(apps, intent.text), windowRows(windows, intent.text), settingRows(intent.text),
        runRows(intent), cleanBackendRows(backendRows));
}

function visibleRows(query, apps, windows, backendRows) {
    return LauncherSearch.rank(buildRows(query, apps, windows, backendRows), query);
}

// Back-end replies: {query, rows} on success.
function parseSearchReply(text) {
    try {
        const data = JSON.parse(text);
        if (data && Array.isArray(data.rows)) return {ok: true, query: String(data.query || ""), rows: cleanBackendRows(data.rows)};
    } catch (e) { }
    return {ok: false, query: "", rows: []};
}

// Action replies carry {"error": "..."} on failure.
function parseActionReply(text, exitOk) {
    try {
        const data = JSON.parse(text);
        if (data && typeof data === "object" && data.error) return String(data.error);
    } catch (e) { }
    return exitOk ? "" : "The action could not be completed";
}

// Split an Exec value by the Desktop Entry quoting rules: whitespace separates
// arguments, double quotes group, and inside quotes a backslash escapes
// " ` $ and \. No shell is involved.
function splitExec(line) {
    const args = [], text = String(line || "");
    let cur = "", started = false, quoted = false;
    for (let i = 0; i < text.length; i++) {
        const ch = text.charAt(i);
        if (quoted) {
            if (ch === "\\" && i + 1 < text.length && '"`$\\'.includes(text.charAt(i + 1))) cur += text.charAt(++i);
            else if (ch === '"') quoted = false;
            else cur += ch;
        } else if (ch === '"') { quoted = true; started = true; }
        else if (/\s/.test(ch)) { if (started) { args.push(cur); cur = ""; started = false; } }
        else { cur += ch; started = true; }
    }
    if (started) args.push(cur);
    return args;
}

function stripPrefix(text, prefix) { return text.startsWith(prefix) ? text.slice(prefix.length) : null; }

// What activating a row means. `script` is "command" (aurora-command.py) or
// "clipboard" (aurora-clipboard.py); `args` follow the script name.
function activation(row) {
    if (!row) return {kind: "none"};
    const id = String(row.appId || ""), exec = String(row.exec || "");
    if (row.sectionLabel === "Apps") {
        const argv = splitExec(exec);
        if (!argv.length) return {kind: "none"};
        return {kind: "app", argv: row.terminal === true ? ["kitty", "-e"].concat(argv) : argv};
    }
    if (id.startsWith("window:")) return {kind: "window", address: id.slice(7)};
    if (id.startsWith("setting:")) return {kind: "setting", panel: id.slice(8).split(":")[0], argument: exec};
    if (id === "nova-run") return {kind: "command", script: "command", args: ["terminal", exec]};
    let v;
    if ((v = stripPrefix(exec, "aurora-calc:")) !== null) return {kind: "command", script: "command", args: ["copy", v]};
    if ((v = stripPrefix(exec, "aurora-clip:")) !== null) return {kind: "command", script: "clipboard", args: ["copy", v]};
    if ((v = stripPrefix(exec, "aurora-web:")) !== null) return {kind: "command", script: "command", args: ["web", v]};
    if (row.sectionLabel === "Files") {
        const path = stripPrefix(exec, "aurora-file:");
        return {kind: "command", script: "command", args: ["open-file", path !== null ? path : exec]};
    }
    return {kind: "none"};
}

// Indices where a new section label starts.
function sectionStarts(rows) {
    const out = [];
    rows.forEach((r, i) => { if (i === 0 || rows[i - 1].sectionLabel !== r.sectionLabel) out.push(i); });
    return out;
}

function nextSectionStart(rows, index, backwards) {
    const starts = sectionStarts(rows);
    if (!starts.length) return -1;
    if (backwards) {
        for (let i = starts.length - 1; i >= 0; i--) if (starts[i] < index) return starts[i];
        return starts[starts.length - 1];
    }
    for (let i = 0; i < starts.length; i++) if (starts[i] > index) return starts[i];
    return starts[0];
}

function clampIndex(index, count) { return count <= 0 ? -1 : Math.max(0, Math.min(count - 1, index)); }

function fileUrl(path) { return "file://" + String(path).split("/").map(encodeURIComponent).join("/"); }

// "theme" for a name, "file" for an absolute path, "letter" when empty.
function iconKind(icon) {
    const v = String(icon || "");
    return !v ? "letter" : v.startsWith("/") ? "file" : "theme";
}

function firstLetter(name) { const s = String(name || "").trim(); return s ? s.charAt(0).toUpperCase() : "?"; }
