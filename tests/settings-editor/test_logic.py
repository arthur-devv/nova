"""AT-07: SettingsEditorLogic.js under node (the file is loaded as plain script)."""
import json, os, shutil, subprocess, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
LOGIC = os.path.join(HERE, "..", "..", "home", ".config", "hypr", "scripts", "quickshell",
                     "settings", "SettingsEditorLogic.js")

def run_js(body):
    node = shutil.which("node")
    if not node:
        raise unittest.SkipTest("node not installed")
    prog = ("const fs=require('fs');"
            "const src=fs.readFileSync(process.argv[1],'utf8').replace('.pragma library','');"
            "const L=new Function(src+';return {normaliseTab,keysText,describe,conflicts,conflictIndices,validateLayout,"
            "validateOption,validateKey,validateAction,validateArgument,validateCommand,validateWorkspaceCount,validateScale,"
            "validateFolder,validateChannel,validateMonitor,validateBinding,moveItem,moveUp,moveDown,removeAt,insertAt,"
            "clone,equal,filterBindings,draftErrors,scaleChoices,pointerText};')();"
            + body)
    p = subprocess.run([node, "-e", prog, LOGIC], capture_output=True, text=True, timeout=30)
    if p.returncode != 0:
        raise AssertionError(p.stderr)
    return json.loads(p.stdout)


class TestLogic(unittest.TestCase):
    def test_at07_tabs(self):
        r = run_js("console.log(JSON.stringify([0,2,3,4,'3','4',1,'1','x',9,-1,null,undefined,2.5,{},[]].map(L.normaliseTab)))")
        self.assertEqual(r, [0, 2, 3, 4, 3, 4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])

    def test_at07_keys_and_conflicts(self):
        r = run_js("""
const b = {modifiers:['MAIN','SHIFT'], key:'q', action:'killactive', argument:'', flags:[]};
const l = [{modifiers:['MAIN'],key:'Q',action:'a'},{modifiers:['SUPER'],key:'Q',action:'b'},{modifiers:['ALT'],key:'Q',action:'c'}];
console.log(JSON.stringify({
  s: L.keysText(b,'SUPER'), a: L.keysText(b,'ALT'), bad: L.keysText(null,'x'),
  d: L.describe({action:'exec',argument:'kitty'}), d0: L.describe({action:'killactive'}),
  cs: L.conflictIndices(l,'SUPER'), ca: L.conflictIndices(l,'ALT'), cc: L.conflictIndices(l,'CTRL')}))""")
        self.assertEqual(r["s"], "Super + Shift + Q")
        self.assertEqual(r["a"], "Alt + Shift + Q")
        self.assertEqual(r["bad"], "")
        self.assertEqual(r["d"], "exec kitty")
        self.assertEqual(r["d0"], "killactive")
        self.assertEqual(r["cs"], [0, 1])
        self.assertEqual(r["ca"], [0, 2])
        self.assertEqual(r["cc"], [])

    def test_at07_validators(self):
        r = run_js("""
const v = (f, xs) => xs.map(x => L[f](x) === '');
console.log(JSON.stringify({
  layout: v('validateLayout', ['us','de','ch(fr)','pt(nodeadkeys)','US','u','abcdefghi','us()','de(x y)',1,null]),
  option: v('validateOption', ['caps:escape','grp:alt_shift_toggle','caps','Caps:x',':x','a:',null]),
  count: v('validateWorkspaceCount', [1,20,0,21,2.5,'3',null]),
  scale: v('validateScale', [0.5,1,3,0.4,3.1,'1',NaN]),
  folder: v('validateFolder', ['~/Pictures','/data','rel','~','a\\u0000b',null]),
  channel: v('validateChannel', ['stable','testing','nightly']),
  key: v('validateKey', ['Return','mouse:272','code:10','','a b',null,'x'.repeat(64),'x'.repeat(65)]),
  action: v('validateAction', ['exec','killactive','Exec','1a','',null]),
  arg: v('validateArgument', ['','ok','a\\nb','a\\u0000',null,'x'.repeat(1024),'x'.repeat(1025)]),
  cmd: v('validateCommand', ['kitty','',' ','a\\nb',null,'x'.repeat(4096),'x'.repeat(4097)])}))""")
        self.assertEqual(r["layout"], [True, True, True, True, False, False, False, False, False, False, False])
        self.assertEqual(r["option"], [True, True, False, False, False, False, False])
        self.assertEqual(r["count"], [True, True, False, False, False, False, False])
        self.assertEqual(r["scale"], [True, True, True, False, False, False, False])
        self.assertEqual(r["folder"], [True, True, False, False, False, False])
        self.assertEqual(r["channel"], [True, True, False])
        self.assertEqual(r["key"], [True, True, True, False, False, False, True, False])
        self.assertEqual(r["action"], [True, True, False, False, False, False])
        self.assertEqual(r["arg"], [True, True, False, False, False, True, False])
        self.assertEqual(r["cmd"], [True, False, False, False, False, True, False])

    def test_at07_validators_agree_with_backend(self):
        import sys
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import test_backend  # noqa: F401  (sets up novasettings path)
        ns = test_backend.novasettings
        base = ns.load(os.path.join("/nonexistent-dir", "x.json"))[0]
        for layout in ["us", "ch(fr)", "US", "de(", "abcdefghi", "a"]:
            s = json.loads(json.dumps(base)); s["keyboard"]["layouts"] = [layout]
            ok_py = not ns.has_errors(ns.validate(s))
            ok_js = run_js("console.log(JSON.stringify(L.validateLayout(%s)===''))" % json.dumps(layout))
            self.assertEqual(ok_py, ok_js, layout)
        for n in [1, 20, 0, 21]:
            s = json.loads(json.dumps(base)); s["general"]["workspaceCount"] = n
            self.assertEqual(not ns.has_errors(ns.validate(s)),
                             run_js("console.log(JSON.stringify(L.validateWorkspaceCount(%d)===''))" % n), n)

    def test_at07_garbage_and_helpers(self):
        r = run_js("""
const junk = [undefined,null,0,1,'x',NaN,{},[],[[]],{a:{b:1}},()=>1,Symbol?'s':'s'];
let threw = 0;
for (const f of Object.keys(L)) for (const a of junk) for (const b of junk) {
  try { L[f](a,b,a); } catch (e) { threw++; console.error(f, String(e)); }
}
const arr=[1,2,3];
console.log(JSON.stringify({threw, up:L.moveUp(arr,1), down:L.moveDown(arr,1), edge:L.moveUp(arr,0), edge2:L.moveDown(arr,2),
  rm:L.removeAt(arr,0), rmBad:L.removeAt(arr,9), orig:arr, ins:L.insertAt(arr,1,9),
  eq:[L.equal({a:[1,{b:2}]},{a:[1,{b:2}]}), L.equal({a:1},{a:2}), L.equal([1],[1,2]), L.equal(null,{}), L.equal([], {})],
  cl:(function(){const o={a:[1]};const c=L.clone(o);c.a.push(2);return [o.a.length,c.a.length]})(),
  sc:L.scaleChoices(1.1), sc2:L.scaleChoices(1.5), pt:L.pointerText('/keyboard/layouts/0'),
  filt:L.filterBindings([{modifiers:['MAIN'],key:'Q',action:'exec',argument:'kitty'},{modifiers:[],key:'a',action:'x'}],'SUPER','KITT'),
  errs:L.draftErrors({}).length > 0, errsNull:L.draftErrors(null).length}))""")
        self.assertEqual(r["threw"], 0)
        self.assertEqual((r["up"], r["down"], r["edge"], r["edge2"]), ([2, 1, 3], [1, 3, 2], [1, 2, 3], [1, 2, 3]))
        self.assertEqual(r["rm"], [2, 3]); self.assertEqual(r["rmBad"], [1, 2, 3]); self.assertEqual(r["orig"], [1, 2, 3])
        self.assertEqual(r["ins"], [1, 9, 2, 3])
        self.assertEqual(r["eq"], [True, False, False, False, False])
        self.assertEqual(r["cl"], [1, 2])
        self.assertEqual(r["sc"], [1, 1.1, 1.25, 1.5, 1.75, 2])
        self.assertEqual(r["sc2"], [1, 1.25, 1.5, 1.75, 2])
        self.assertEqual(r["pt"], "keyboard › layouts › 0")
        self.assertEqual(r["filt"], [0])
        self.assertTrue(r["errs"])

    def test_draft_errors_clean_for_defaults(self):
        import sys
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import test_backend
        ns = test_backend.novasettings
        d = json.load(open(test_backend.ref("default-settings.json")))
        r = run_js("console.log(JSON.stringify(L.draftErrors(%s)))" % json.dumps(d))
        self.assertEqual(r, [])
        d2 = ns.load("/nonexistent-dir/x.json")[0]
        r = run_js("console.log(JSON.stringify(L.draftErrors(%s)))" % json.dumps(d2))
        self.assertEqual(r, [])


if __name__ == "__main__":
    unittest.main()
