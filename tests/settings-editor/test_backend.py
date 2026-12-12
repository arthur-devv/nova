"""AT-01..AT-06, AT-16, AT-17 (unit and static tests)."""
import json, os, re, shutil, stat, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
BACKEND = os.path.join(ROOT, "home", ".local", "bin", "nova-settings-edit")
QMLDIR = os.path.join(ROOT, "home", ".config", "hypr", "scripts", "quickshell")


def ref(name):
    """Reference file: inbox if present, else the repository copy."""
    p = os.path.join("/mission/inbox", name)
    if os.path.exists(p):
        return p
    for cand in (os.path.join(ROOT, "home", ".local", "lib", "nova", name),
                 os.path.join(ROOT, "home", ".local", "share", "nova", name),
                 os.path.join(QMLDIR, "shell", name),
                 os.path.join(QMLDIR, "premium", name)):
        if os.path.exists(cand):
            return cand
    raise FileNotFoundError(name)


LIB = os.path.dirname(ref("novasettings.py"))
sys.path.insert(0, LIB)
import novasettings, novacompile  # noqa: E402


class Env(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.home = os.path.join(self.tmp, "home")
        os.makedirs(self.home)
        self.env = {"PATH": os.environ["PATH"], "HOME": self.home,
                    "XDG_CONFIG_HOME": os.path.join(self.home, ".config"),
                    "NOVA_LIB_DIR": LIB}
        self.path = os.path.join(self.home, ".config", "nova", "settings.json")

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def run_be(self, *args, stdin=b""):
        p = subprocess.run([sys.executable, BACKEND, *args], input=stdin,
                           capture_output=True, env=self.env, timeout=30)
        return p.returncode, p.stdout.decode(), p.stderr.decode()

    def write(self, text):
        os.makedirs(os.path.dirname(self.path), exist_ok=True)
        with open(self.path, "w") as f:
            f.write(text)

    def valid(self):
        return novasettings.load(os.path.join(self.tmp, "none.json"))[0]


class TestLoad(Env):
    def test_at01_no_file(self):
        rc, out, _ = self.run_be("load")
        self.assertEqual(rc, 0)
        d = json.loads(out)
        self.assertFalse(d["exists"])
        self.assertEqual(d["settings"], novasettings.load(self.path)[0])
        self.assertEqual(d["settings"]["general"], novasettings.DEFAULTS["general"])
        self.assertTrue(any(x["level"] == "warning" for x in d["diagnostics"]))
        self.assertTrue(d["actions"])
        self.assertEqual(d["actions"], sorted(d["actions"]))
        for a in ("exec", "killactive", "workspace", "movefocus", "resizeactive"):
            self.assertIn(a, d["actions"])
        # every listed action is known to the compiler (not "unknown action")
        for a in d["actions"]:
            notes = []
            try:
                novacompile._dispatcher(a, "", [], notes)
            except Exception as e:
                self.assertNotIn("unknown action", str(e), a)

    def test_at02_valid_v1_corrupt(self):
        s = self.valid()
        s["general"]["workspaceCount"] = 7
        self.write(json.dumps(s))
        d = json.loads(self.run_be("load")[1])
        self.assertTrue(d["exists"])
        self.assertEqual(d["settings"]["general"]["workspaceCount"], 7)
        # v1: whatever novasettings makes of it
        v1 = os.path.join(self.home, ".config", "nova", "settings-v1")
        self.write('{"version": 1}')
        rc, out, _ = self.run_be("load")
        self.assertEqual(rc, 0)
        # Compare with novasettings run in the same environment as the back end
        # (the last-good copy lives in that environment's state folder).
        probe = subprocess.run([sys.executable, "-I", "-c",
                                "import sys,json;sys.path.insert(0,sys.argv[1]);import novasettings;"
                                "print(json.dumps(novasettings.load(sys.argv[2])[0]))", LIB, self.path],
                               capture_output=True, env=self.env, timeout=30, check=True)
        self.assertEqual(json.loads(out)["settings"], json.loads(probe.stdout))
        self.write("{not json")
        rc, out, _ = self.run_be("load")
        self.assertEqual(rc, 0)
        d = json.loads(out)
        self.assertTrue(d["diagnostics"])
        self.assertIn("general", d["settings"])


class TestSave(Env):
    def test_at03_valid(self):
        s = self.valid()
        s["general"]["workspaceCount"] = 3
        s["legacy"] = {"old": [1, 2]}
        s["futureKey"] = "x"
        rc, out, _ = self.run_be("save", stdin=json.dumps(s).encode())
        self.assertEqual(rc, 0, out)
        r = json.loads(out)
        self.assertTrue(r["ok"])
        self.assertEqual(r["settings"]["legacy"], {"old": [1, 2]})
        disk = json.load(open(self.path))
        self.assertEqual(disk["futureKey"], "x")
        self.assertEqual(disk["general"]["workspaceCount"], 3)
        self.assertEqual(stat.S_IMODE(os.stat(self.path).st_mode), 0o600)
        self.assertEqual([f for f in os.listdir(os.path.dirname(self.path)) if f.endswith(".tmp")], [])

    def test_at04_invalid(self):
        SECRET = "zz-secret-value-9"
        cases = {}
        s = self.valid(); s["keyboard"]["layouts"] = ["US_" + SECRET]; cases["layout"] = s
        s = self.valid(); s["general"]["workspaceCount"] = 99; cases["count"] = s
        s = self.valid(); s["startup"] = [{"command": "", "shell": False}]; cases["startup"] = s
        orig = json.dumps(self.valid())
        self.write(orig)
        for name, s in cases.items():
            with self.subTest(name):
                rc, out, _ = self.run_be("save", stdin=json.dumps(s).encode())
                self.assertEqual(rc, 1)
                r = json.loads(out)
                self.assertFalse(r["ok"])
                self.assertTrue(r["diagnostics"])
                for dg in r["diagnostics"]:
                    self.assertIn("pointer", dg)
                    self.assertTrue(dg["pointer"].startswith("/"), dg)
                self.assertNotIn(SECRET, out)
                self.assertNotIn("99", re.sub(r'"pointer": "[^"]*"', "", out))
                self.assertEqual(open(self.path).read(), orig)

    def test_at05_limits_usage_defaults(self):
        for data in (b"x" * (1024 * 1024 + 10), b"not json", b'{"a":' + b" " * (1024 * 1024)):
            rc, out, _ = self.run_be("save", stdin=data)
            self.assertEqual(rc, 1)
            self.assertFalse(json.loads(out)["ok"])
            self.assertFalse(os.path.exists(self.path))
        self.assertEqual(self.run_be()[0], 2)
        self.assertEqual(self.run_be("bogus")[0], 2)
        self.assertEqual(self.run_be("load", "x")[0], 2)
        # defaults: present -> file; missing -> DEFAULTS
        bindir = os.path.join(self.tmp, "x", "bin")
        os.makedirs(bindir)
        copy = os.path.join(bindir, "nova-settings-edit")
        shutil.copy(BACKEND, copy)
        run = lambda: json.loads(subprocess.run([sys.executable, copy, "defaults"], capture_output=True,
                                                env=self.env).stdout)
        self.assertEqual(run(), novasettings.DEFAULTS)
        sharedir = os.path.join(self.tmp, "x", "share", "nova")
        os.makedirs(sharedir)
        shutil.copy(ref("default-settings.json"), sharedir)
        self.assertEqual(run(), json.load(open(ref("default-settings.json"))))

    def test_at06_nothing_executed(self):
        marker = os.path.join(self.tmp, "marker")
        s = self.valid()
        s["startup"] = [{"command": "touch " + marker, "shell": True}]
        s["keybindings"]["list"] = [{"modifiers": ["MAIN"], "key": "Q", "action": "exec",
                                     "argument": "touch " + marker, "flags": []}]
        self.assertEqual(self.run_be("save", stdin=json.dumps(s).encode())[0], 0)
        self.run_be("load")
        self.assertFalse(os.path.exists(marker))
        found = [f for r, _, fs in os.walk(self.home) for f in fs if f.endswith(".lua")]
        self.assertEqual(found, [])
        src = open(BACKEND).read()
        for bad in ("subprocess", "os.system", "eval(", "exec(", "compile_file", "novacompile.compile"):
            self.assertNotIn(bad, src)


class TestRegistryStatic(unittest.TestCase):
    def test_at16_registry(self):
        reg = os.path.join(QMLDIR, "shell", "PanelRegistry.js")
        orig = open(ref("PanelRegistry.js")).read()
        new = open(reg).read()
        node = shutil.which("node")
        if not node:
            self.skipTest("node missing")
        script = ("const fs=require('fs');const src=fs.readFileSync(process.argv[1],'utf8').replace('.pragma library','');"
                  "const m=new Function(src+';return {PANELS,RESERVED,lookup};')();"
                  "console.log(JSON.stringify({p:m.PANELS,r:m.RESERVED,l:m.lookup('advancedsettings')}))")
        get = lambda f: json.loads(subprocess.run([node, "-e", script, f], capture_output=True, check=True).stdout)
        a, b = get(ref("PanelRegistry.js")), get(reg)
        self.assertEqual(b["l"]["status"], "ok")
        e = b["l"]["entry"]
        self.assertEqual((e["file"], e["placement"], e["width"], e["height"], e["argumentProperty"]),
                         ("settings/SettingsPopup.qml", "centre", 880, 640, "currentTab"))
        self.assertNotIn("advancedsettings", b["r"])
        if not os.path.exists("/mission/inbox/PanelRegistry.js"):
            return  # in the repository the other rows are covered by tests/nova-shell/test_registry.py
        self.assertEqual([x for x in a["r"] if x != "advancedsettings"], b["r"])
        self.assertEqual(a["p"], [x for x in b["p"] if "advancedsettings" not in x["names"]])
        self.assertEqual(len(b["p"]), len(a["p"]) + 1)

    def test_at17_static(self):
        files = [os.path.join(QMLDIR, "settings", f) for f in ("SettingsPopup.qml", "SettingsEditorLogic.js")]
        for f in files:
            src = open(f).read()
            self.assertNotRegex(src, r"\beval\s*\(")
            self.assertNotIn("Qt.include", src)
            self.assertNotRegex(src, r"""["'](sh|bash)["']\s*,\s*["']-c""")
            self.assertNotRegex(src, r"(sh|bash)\s+-c")
        qml = open(files[0]).read()
        self.assertRegex(qml, r"Process\s*\{[^}]*command:\s*\[|component Job: Process \{[^}]*?command: \[")
        lint = "/usr/lib/qt6/bin/qmllint"
        if os.path.exists(lint):
            stubs = os.path.join(HERE, "stubs")
            p = subprocess.run([lint, "-I", stubs, "-I", os.path.dirname(ref("Panel.qml")), "-I", QMLDIR,
                                files[0]], capture_output=True, text=True)
            errs = [l for l in (p.stdout + p.stderr).splitlines() if re.search(r"\berror\b", l, re.I)]
            self.assertEqual(errs, [], "\n".join(errs))


if __name__ == "__main__":
    unittest.main()
