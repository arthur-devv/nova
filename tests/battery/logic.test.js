// U-level tests AT-01..AT-07, AT-13, AT-14 (node:test).
const test = require("node:test"), assert = require("node:assert"), fs = require("fs"),
      path = require("path"), vm = require("vm"), cp = require("child_process")
const root = path.resolve(__dirname, "../../home/.config/hypr/scripts/quickshell")
function load(file) {
    const src = fs.readFileSync(path.join(root, file), "utf8").replace(/^\.pragma library.*$/m, "")
    const ctx = vm.createContext({})
    vm.runInContext(src, ctx)
    return ctx
}
const L = load("battery/BatteryLogic.js")
const bat = (percent, state, extra) => Object.assign({ id: "SECRET-ID-1", percent, state, minutesRemaining: null }, extra)

test("AT-01 durationText", () => {
    const e = [[0, "0 min"], [5, "5 min"], [59, "59 min"], [60, "1 h"], [65, "1 h 5 min"], [125, "2 h 5 min"],
               [null, ""], [-3, ""], [NaN, ""]]
    for (const [i, o] of e) assert.strictEqual(L.durationText(i), o)
    assert.strictEqual(L.durationText(undefined), "")
    assert.strictEqual(L.durationText("5"), "")
})
test("AT-02 summary status lines and percent", () => {
    const s = (p) => L.summary(p)
    assert.strictEqual(s({ batteries: [bat(50, "charging", { minutesRemaining: 65 })] }).statusText, "Charging · full in 1 h 5 min")
    assert.strictEqual(s({ batteries: [bat(50, "charging")] }).statusText, "Charging")
    assert.strictEqual(s({ batteries: [bat(50, "discharging", { minutesRemaining: 200 })] }).statusText, "On battery · 3 h 20 min left")
    assert.strictEqual(s({ batteries: [bat(50, "discharging")] }).statusText, "On battery")
    assert.strictEqual(s({ batteries: [bat(100, "full"), bat(100, "full")] }).statusText, "Fully charged")
    assert.strictEqual(s({ onAc: true, batteries: [bat(80, "not-charging")] }).statusText, "Plugged in, not charging")
    assert.strictEqual(s({ onAc: false, batteries: [bat(80, "not-charging")] }).statusText, "Battery status unknown")
    assert.strictEqual(s({ batteries: [bat(80, "bogus")] }).statusText, "Battery status unknown")
    // precedence
    assert.strictEqual(s({ batteries: [bat(50, "discharging"), bat(50, "charging")] }).statusText, "Charging")
    assert.strictEqual(s({ onAc: true, batteries: [bat(100, "full"), bat(50, "not-charging")] }).statusText, "Plugged in, not charging")
    // time from first battery
    assert.strictEqual(s({ batteries: [bat(50, "discharging", { minutesRemaining: 30 }), bat(50, "discharging", { minutesRemaining: 90 })] }).statusText, "On battery · 30 min left")
    // percent
    assert.strictEqual(s({ combinedPercent: 70, batteries: [bat(10, "full"), bat(90, "full")] }).percent, 70)
    assert.strictEqual(s({ batteries: [bat(10, "full"), bat(90, "full")] }).percent, 10)
    assert.strictEqual(s({ combinedPercent: -5, batteries: [bat(10, "full")] }).percent, 0)
    assert.strictEqual(s({ combinedPercent: 140, batteries: [bat(10, "full")] }).percent, 100)
    assert.strictEqual(s({ combinedPercent: 54.6, batteries: [bat(10, "full")] }).percent, 55)
    assert.strictEqual(s({ batteries: [{ state: "full" }] }).percent, 0)
    assert.strictEqual(s({ batteries: [bat("x", "full")] }).percent, 0)
    assert.strictEqual(s({ batteries: [bat(5, "charging")] }).charging, true)
    assert.strictEqual(s({ batteries: [] }).hasBattery, false)
})
test("AT-03 bands", () => {
    const b = (p, st) => L.summary({ batteries: [bat(p, st)] }).band
    const exp = [[25, "normal"], [20, "normal"], [19, "warning"], [10, "warning"], [9, "error"]]
    for (const [p, e] of exp) assert.strictEqual(b(p, "discharging"), e, "p=" + p)
    assert.strictEqual(b(5, "charging"), "normal")
})
test("AT-04 batteryRows", () => {
    const rows = L.batteryRows({ batteries: [bat(10, "charging", { id: "BAT0" }), bat(20, "discharging", { id: "BAT1" }),
        bat(100, "full"), bat(1, "not-charging"), bat(2, "weird")] })
    assert.deepStrictEqual(Array.from(rows, r => r.label), ["Battery 1", "Battery 2", "Battery 3", "Battery 4", "Battery 5"])
    assert.deepStrictEqual(Array.from(rows, r => r.stateText), ["Charging", "Discharging", "Full", "Not charging", "Unknown"])
    assert.deepStrictEqual(Array.from(rows, r => r.percent), [10, 20, 100, 1, 2])
    assert.ok(!JSON.stringify(rows).includes("BAT") && !JSON.stringify(rows).includes("SECRET"))
})
test("AT-05 sourceText", () => {
    assert.strictEqual(L.sourceText({ onAc: true }), "AC adapter")
    assert.strictEqual(L.sourceText({ onAc: false }), "Battery")
    assert.strictEqual(L.sourceText({ onAc: null }), "Unknown")
    assert.strictEqual(L.sourceText({}), "Unknown")
    assert.strictEqual(L.sourceText(null), "Unknown")
})
test("AT-06 profileChoices", () => {
    const c = L.profileChoices({ available: true, active: "balanced", choices: ["performance", "power-saver", "balanced"] })
    assert.deepStrictEqual(Array.from(c, x => x.name), ["power-saver", "balanced", "performance"])
    assert.deepStrictEqual(Array.from(c, x => x.label), ["Power saver", "Balanced", "Performance"])
    assert.deepStrictEqual(Array.from(c, x => x.active), [false, true, false])
    assert.deepStrictEqual(Array.from(L.profileChoices({ choices: ["balanced", "bogus"], active: "x" }), x => x.name), ["balanced"])
    assert.strictEqual(L.profileChoices({ available: false, choices: ["balanced"] }).length, 0)
    assert.strictEqual(L.profileChoices({ available: true, choices: [] }).length, 0)
    assert.strictEqual(L.profileChoices(null).length, 0)
})
test("AT-07 garbage input never throws", () => {
    const inputs = [null, undefined, {}, "x", { batteries: "bad" }, { batteries: [null, 3, "a", []] }, 5, [], { batteries: [{ percent: {} , state: 5 }] }]
    for (const name of Object.keys(L)) {
        if (typeof L[name] !== "function") continue
        for (const i of inputs) assert.doesNotThrow(() => L[name](i), name)
    }
})
test("AT-13 registry", () => {
    const R = load("shell/PanelRegistry.js")
    const ref = fs.existsSync("/mission/inbox/PanelRegistry.js") ? "/mission/inbox/PanelRegistry.js" : null
    const b = R.lookup("battery")
    assert.strictEqual(b.status, "ok")
    assert.strictEqual(b.entry.file, "battery/BatteryPanel.qml")
    assert.strictEqual(b.entry.placement, "corner")
    assert.deepStrictEqual([b.entry.width, b.entry.height], [400, 480])
    const p = R.lookup("power"), cc = R.lookup("controlcenter")
    assert.strictEqual(p.status, "ok")
    assert.strictEqual(JSON.stringify(Object.assign({}, p.entry, { names: 0 })), JSON.stringify(Object.assign({}, cc.entry, { names: 0 })))
    assert.ok(Array.from(cc.entry.names).includes("power"))
    assert.ok(!R.RESERVED.includes("battery") && !R.RESERVED.includes("power"))
    if (ref) {
        const O = (() => { const src = fs.readFileSync(ref, "utf8").replace(/^\.pragma library.*$/m, ""); const c = vm.createContext({}); vm.runInContext(src, c); return c })()
        const norm = (rows) => rows.map(r => JSON.stringify(r))
        const oldRows = norm(O.PANELS), newRows = norm(R.PANELS)
        const strip = (r) => JSON.stringify(Object.assign({}, r, { names: Array.from(r.names).filter(n => n !== "power") }))
        const cmp = (r) => strip(JSON.parse(r))
        assert.strictEqual(newRows.length, oldRows.length + 1)
        assert.strictEqual(JSON.stringify(newRows.slice(0, oldRows.length).map(cmp)), JSON.stringify(oldRows.map(cmp)))
        assert.strictEqual(JSON.stringify(Array.from(R.RESERVED)), JSON.stringify(Array.from(O.RESERVED).filter(n => n !== "battery" && n !== "power")))
        // every other name resolves identically
        for (const row of O.PANELS) for (const n of row.names)
            {
            const a = R.lookup(n), b = O.lookup(n)
            if (a && a.entry) a.entry.names = 0
            if (b && b.entry) b.entry.names = 0
            assert.strictEqual(JSON.stringify(a), JSON.stringify(b), n)
        }
    }
})
test("AT-14 static checks", () => {
    const qml = fs.readFileSync(path.join(root, "battery/BatteryPanel.qml"), "utf8")
    assert.ok(!/\bProcess\b/.test(qml))
    assert.ok(!/execDetached/.test(qml))
    assert.ok(!/\.id\b|\["id"\]|\['id'\]/.test(qml))
    const js = fs.readFileSync(path.join(root, "battery/BatteryLogic.js"), "utf8")
    assert.ok(!/\.id\b|\["id"\]|\beval\b/.test(js))
})
test("AT-14 qmllint", { skip: !fs.existsSync("/usr/lib/qt6/bin/qmllint") }, () => {
    const dir = fs.mkdtempSync(path.join(require("os").tmpdir(), "bat-fixture-"))
    try {
        cp.execFileSync(path.join(__dirname, "make_fixture.sh"), [dir + "/f"].map(x => (fs.mkdirSync(x), x)))
        const r = cp.spawnSync("/usr/lib/qt6/bin/qmllint", ["-I", dir + "/f", dir + "/f/battery/BatteryPanel.qml"], { encoding: "utf8" })
        const errors = (r.stdout + r.stderr).split("\n").filter(l => /^\s*Error|error:/i.test(l) && !/import|Failed to import|not found/i.test(l))
        assert.deepStrictEqual(errors, [], r.stdout + r.stderr)
    } finally { fs.rmSync(dir, { recursive: true, force: true }) }
})
