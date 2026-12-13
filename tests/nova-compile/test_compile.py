"""Acceptance tests AT-01..AT-13 for the settings compiler (CR-003)."""
import copy
import hashlib
import json
import os
import shutil
import statistics
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
LIB = ROOT / "home" / ".local" / "lib" / "nova"
CLI = ROOT / "home" / ".local" / "bin" / "nova-settings"
sys.path.insert(0, str(LIB))

LUA = shutil.which("lua")
LUAC = shutil.which("luac")
NEEDS_LUA = unittest.skipUnless(LUA, "lua is not installed")
NEEDS_LUAC = unittest.skipUnless(LUAC, "luac is not installed")


class Env(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="nova-compile-")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.saved = dict(os.environ)
        self.addCleanup(self._restore)
        home = Path(self.tmp) / "home"
        home.mkdir()
        self.home = home
        for var, sub in (("XDG_CONFIG_HOME", ".config"), ("XDG_STATE_HOME", ".state"),
                         ("XDG_CACHE_HOME", ".cache")):
            os.environ[var] = str(home / sub)
        os.environ["HOME"] = str(home)
        os.environ.pop("XDG_RUNTIME_DIR", None)
        import novacompile, novasettings
        self.nc, self.ns = novacompile, novasettings

    def _restore(self):
        os.environ.clear()
        os.environ.update(self.saved)

    def settings(self, **over):
        s = copy.deepcopy(self.ns.DEFAULTS)
        for k, v in over.items():
            s[k] = v
        return s

    def compile(self, settings, source="defaults"):
        return self.nc.compile(settings, settings_path="/cfg/settings.json", source=source)

    def run_stub(self, lua_text):
        p = Path(self.tmp) / "out.lua"
        p.write_bytes(lua_text.encode("utf-8"))
        r = subprocess.run([LUA, str(HERE / "stub.lua"), str(p)], capture_output=True, timeout=10)
        self.assertEqual(r.returncode, 0, r.stderr.decode())
        return json.loads(r.stdout.decode("utf-8", "surrogatepass"))

    def binds(self, bindings, main="SUPER"):
        s = self.settings(keybindings={"mainModifier": main, "list": bindings})
        text, diags = self.compile(s)
        return [c["args"] for c in self.run_stub(text) if c["name"] == "bind"], diags, text


def bind(action, argument="", mods=("MAIN",), key="a", flags=()):
    return {"modifiers": list(mods), "key": key, "action": action, "argument": argument,
            "flags": list(flags)}


FULL = {
    "version": 2,
    "general": {"workspaceCount": 3},
    "keyboard": {"layouts": ["us", "de(nodeadkeys)"], "options": ["grp:alt_shift_toggle", "caps:escape"]},
    "keybindings": {"mainModifier": "ALT", "list": [
        bind("exec", "kitty --title a", key="Return"),
        bind("killactive", mods=("MAIN", "SHIFT"), key="q"),
        bind("workspace", "2", key="2"),
        bind("resizeactive", "10 -20", mods=("MAIN", "CTRL"), key="Right", flags=("repeat",)),
        bind("movewindow", "", key="mouse:272", flags=("mouse",)),
    ]},
    "startup": [{"command": "waybar --x", "shell": False}, {"command": "a | b", "shell": True},
                {"command": "foo; bar", "shell": False}],
    "monitors": [
        {"match": {"name": "DP-1"}, "mode": {"width": 2560, "height": 1440, "refresh": 143.998},
         "position": {"x": 0, "y": 0}, "scale": 1.5, "transform": 0, "enabled": True},
        {"match": {"description": "Acme 27"}, "mode": "preferred", "position": "auto",
         "scale": 1, "transform": 1, "enabled": False},
    ],
}


class TestCompile(Env):
    def full(self):
        d = self.ns.validate(FULL)
        self.assertFalse(self.ns.has_errors(d), d)
        s = copy.deepcopy(self.ns.DEFAULTS)
        for k, v in FULL.items():
            if isinstance(v, dict):
                s[k].update(v)
            else:
                s[k] = v
        return s

    def test_AT01_golden(self):
        text, diags = self.compile(self.full(), source="0" * 64)
        self.assertEqual(diags, [])
        golden = (HERE / "golden" / "full.lua").read_text()
        self.assertEqual(text, golden)

    def test_AT02_deterministic_header(self):
        s = self.full()
        a, _ = self.compile(s, "abc")
        b, _ = self.compile(copy.deepcopy(s), "abc")
        self.assertEqual(a, b)
        lines = a.splitlines()
        self.assertIn("Generated", lines[0])
        self.assertIn("Do not edit", lines[0])
        self.assertIn("/cfg/settings.json", lines[1])
        self.assertIn("abc", lines[2])
        order = [l for l in lines if l.startswith("-- ") and l[3:] in
                 ("Monitors", "Keyboard", "Workspaces", "Key bindings", "Start-up")]
        self.assertEqual(order, ["-- Monitors", "-- Keyboard", "-- Workspaces", "-- Key bindings", "-- Start-up"])

    def test_AT02_hash_from_file(self):
        p = self.home / "s.json"
        p.write_text(json.dumps({"version": 2}))
        text, _ = self.nc.compile_file(p)
        self.assertIn(hashlib.sha256(p.read_bytes()).hexdigest(), text)

    def test_AT03_monitors(self):
        mons = [
            {"match": {"name": "DP-1"}, "mode": {"width": 1920, "height": 1080, "refresh": 60}},
            {"match": {"description": 'X "y"'}, "mode": {"width": 1, "height": 2, "refresh": 59.94}},
            {"match": {"name": "A"}, "mode": {"width": 1, "height": 2, "refresh": 143.9995},
             "position": {"x": -10, "y": 5}, "scale": 0.25, "transform": 7},
            {"match": {"name": "B"}, "enabled": False},
        ]
        text, diags = self.compile(self.settings(monitors=mons))
        got = [c["args"][0] for c in self.run_stub(text) if c["name"] == "monitor"]
        self.assertEqual(got[0], {"output": "DP-1", "mode": "1920x1080@60", "position": "auto",
                                  "scale": 1, "transform": 0})
        self.assertEqual(got[1]["output"], 'desc:X "y"')
        self.assertEqual(got[1]["mode"], "1x2@59.94")
        self.assertEqual(got[2]["mode"], "1x2@144")
        self.assertEqual(got[2]["position"], "-10x5")
        self.assertEqual(got[2]["scale"], 0.25)
        self.assertEqual(got[2]["transform"], 7)
        self.assertEqual(got[3], {"output": "B", "disabled": True})
        text, _ = self.compile(self.settings(monitors=[]))
        got = [c["args"][0] for c in self.run_stub(text) if c["name"] == "monitor"]
        self.assertEqual(got, [{"output": "", "mode": "preferred", "position": "auto", "scale": "auto"}])

    def test_AT04_keyboard(self):
        def kb(layouts, options):
            text, _ = self.compile(self.settings(keyboard={"layouts": layouts, "options": options}))
            return [c for c in self.run_stub(text) if c["name"] == "config"][0]["args"][0]["input"]
        self.assertEqual(kb(["us", "de(nodeadkeys)", "fr"], ["a:b", "c:d"]),
                         {"kb_layout": "us,de,fr", "kb_variant": ",nodeadkeys,", "kb_options": "a:b,c:d"})
        self.assertEqual(kb(["us"], []), {"kb_layout": "us", "kb_variant": "", "kb_options": ""})

    def test_AT05_workspaces(self):
        for n in (1, 5, 20):
            text, _ = self.compile(self.settings(general={"workspaceCount": n}))
            rules = [c["args"][0] for c in self.run_stub(text) if c["name"] == "workspace_rule"]
            self.assertEqual(rules, [{"workspace": str(i), "persistent": True} for i in range(1, n + 1)])

    def float_calls(self, argument, floating, width=2560, height=1440, scale=1, transform=0):
        """Run the compiled togglefloating function against a fake window."""
        _, diags, text = self.binds([bind("togglefloating", argument)])
        self.assertEqual(diags, [])
        fn = text.split('hl.bind("SUPER + a", ', 1)[1].rsplit(")", 1)[0]
        harness = Path(self.tmp) / "float.lua"
        harness.write_text(f"""
local calls = {{}}
local function d(name) return function(a) return {{ name = name, a = a }} end end
hl = {{ dsp = {{ focus = d("focus"), window = {{ float = d("float"), resize = d("resize"), center = d("center") }} }},
  dispatch = function(x) calls[#calls + 1] = x end,
  get_active_window = function() return {{ address = "0xab", floating = {str(floating).lower()},
    monitor = {{ width = {width}, height = {height}, scale = {scale}, transform = {transform} }} }} end }}
local f = {fn}
f()
for _, c in ipairs(calls) do
  local a = c.a or {{}}
  print(c.name, a.action or "-", a.x or "-", a.y or "-", a.window or "-")
end
""")
        r = subprocess.run([LUA, str(harness)], capture_output=True, text=True, timeout=10)
        self.assertEqual(r.returncode, 0, r.stderr)
        return [l.split("\t") for l in r.stdout.strip().splitlines()]

    @NEEDS_LUA
    def test_float_centred(self):
        self.assertEqual(self.float_calls("", False), [
            ["float", "enable", "-", "-", "address:0xab"],
            ["resize", "-", "1536", "936", "address:0xab"],
            ["center", "-", "-", "-", "address:0xab"],
            ["focus", "-", "-", "-", "address:0xab"]])
        self.assertEqual(self.float_calls("", True), [["float", "disable", "-", "-", "address:0xab"]])
        self.assertEqual(self.float_calls("50 50", False, scale=2)[1][2:4], ["640", "360"])
        self.assertEqual(self.float_calls("", False, transform=1)[1][2:4], ["864", "1664"])
        _, diags, _ = self.binds([bind("togglefloating", "huge")])
        self.assertEqual(len(diags), 1)

    def test_AT06_actions_flags_modifiers(self):
        cases = [
            (bind("exec", "  kitty -e x  "), {"dsp": "exec_cmd", "args": ["kitty -e x"]}),
            (bind("killactive"), {"dsp": "window.close", "args": []}),
            (bind("togglefloating", "plain"), {"dsp": "window.float", "args": [{"action": "toggle"}]}),
            (bind("fullscreen"), {"dsp": "window.fullscreen", "args": []}),
            (bind("pseudo"), {"dsp": "window.pseudo", "args": []}),
            (bind("pin"), {"dsp": "window.pin", "args": []}),
            (bind("workspace", "3"), {"dsp": "focus", "args": [{"workspace": 3}]}),
            (bind("workspace", "e+1"), {"dsp": "focus", "args": [{"workspace": "e+1"}]}),
            (bind("workspace", "m-2"), {"dsp": "focus", "args": [{"workspace": "m-2"}]}),
            (bind("workspace", "special:term"), {"dsp": "focus", "args": [{"workspace": "special:term"}]}),
            (bind("movetoworkspace", "4"), {"dsp": "window.move", "args": [{"workspace": 4}]}),
            (bind("movetoworkspace", "e-1"), {"dsp": "window.move", "args": [{"workspace": "e-1"}]}),
            (bind("movefocus", "l"), {"dsp": "focus", "args": [{"direction": "left"}]}),
            (bind("movefocus", "d"), {"dsp": "focus", "args": [{"direction": "down"}]}),
            (bind("movewindow", "u"), {"dsp": "window.move", "args": [{"direction": "up"}]}),
            (bind("movewindow", "", flags=("mouse",)), {"dsp": "window.drag", "args": []}),
            (bind("resizewindow", "", flags=("mouse",)), {"dsp": "window.resize", "args": []}),
            (bind("resizeactive", "10 -20"),
             {"dsp": "window.resize", "args": [{"x": 10, "y": -20, "relative": True}]}),
            (bind("togglespecialworkspace"), {"dsp": "workspace.toggle_special", "args": ["magic"]}),
            (bind("togglespecialworkspace", "scratch"), {"dsp": "workspace.toggle_special", "args": ["scratch"]}),
            (bind("exit"), {"dsp": "exit", "args": []}),
        ]
        binds, diags, _ = self.binds([c[0] for c in cases])
        self.assertEqual(diags, [])
        self.assertEqual(len(binds), len(cases))
        for (b, want), got in zip(cases, binds):
            self.assertEqual(got[1], want, b)
        # modifiers and flags
        binds, _, _ = self.binds([
            bind("exit", mods=("SHIFT", "ALT", "CTRL", "SUPER"), key="x"),
            bind("exit", mods=("MAIN", "SHIFT"), key="y"),
            bind("exit", mods=(), key="z"),
            bind("exit", key="f", flags=("repeat", "locked", "release", "nonConsuming")),
            bind("exit", key="g", flags=("mouse",)),
        ], main="CTRL")
        self.assertEqual(binds[0][0], "SUPER + CTRL + ALT + SHIFT + x")
        self.assertEqual(binds[1][0], "CTRL + SHIFT + y")
        self.assertEqual(binds[2][0], "z")
        self.assertEqual(len(binds[2]), 2)
        self.assertEqual(binds[3][2], {"repeating": True, "locked": True, "release": True,
                                       "non_consuming": True})

    def test_AT07_skips(self):
        items = [bind("exec", "ok", key="a"), bind("frobnicate", "SECRETARG", key="b"),
                 bind("workspace", "notanumber-SECRETARG", key="c"), bind("movefocus", "x", key="d"),
                 bind("resizeactive", "1", key="e"), bind("exec", "", key="f"),
                 bind("resizewindow", "", key="g"), bind("special", key="h"),
                 bind("exit", key="i")]
        binds, diags, text = self.binds(items)
        self.assertEqual([b[0] for b in binds], ["SUPER + a", "SUPER + i"])
        self.assertEqual([d["pointer"] for d in diags],
                         [f"/keybindings/list/{i}" for i in (1, 2, 3, 4, 5, 6, 7)])
        self.assertTrue(all(d["level"] == "warning" for d in diags))
        self.assertNotIn("SECRETARG", json.dumps(diags))

    def test_AT08_startup(self):
        s = self.settings(startup=[{"command": "foo; bar $(x)", "shell": False},
                                   {"command": "a && b | c", "shell": True},
                                   {"command": "echo 'it is' \"ok\"", "shell": False},
                                   {"command": "echo 'unclosed", "shell": False}])
        text, diags = self.compile(s)
        calls = self.run_stub(text)
        self.assertEqual([c["name"] for c in calls if c["name"] in ("on", "exec_cmd")], ["on", "exec_cmd", "exec_cmd", "exec_cmd"])
        cmds = [c["args"][0] for c in calls if c["name"] == "exec_cmd"]
        self.assertEqual(cmds, ["'foo;' bar '$(x)'", "a && b | c", "echo 'it is' ok"])
        self.assertEqual([d["pointer"] for d in diags], ["/startup/3"])
        text, _ = self.compile(self.settings(startup=[]))
        self.assertNotIn("hyprland.start", text)
        self.assertTrue(text.endswith("-- Start-up\n"))

    def test_AT09_hostile_strings(self):
        evil = ['quote"s', "back\\slash", "]] --[[ ]]", "a\nb\rc", "nul\x00byte\x01\x1f\x7f",
                '"); os.execute("x', "\\\"); os.execute(\"x", "uni é 日本 \U0001F600", "lone\ud800sur"]
        for e in evil:
            with self.subTest(e=e):
                s = self.settings(
                    keybindings={"mainModifier": "SUPER", "list": [bind("exec", e)]},
                    monitors=[{"match": {"description": e}}],
                    startup=[{"command": e, "shell": True}])
                text, _ = self.compile(s)
                text.encode("utf-8", "surrogatepass")
                try:
                    text.encode("utf-8")
                except UnicodeEncodeError:
                    self.fail("output not encodable")
                calls = self.run_stub(text)
                want = e.encode("utf-8", "surrogatepass").decode("utf-8", "surrogateescape")
                bound = [c for c in calls if c["name"] == "bind"][0]["args"][1]["args"][0]
                self.assertEqual(bound.strip().encode("utf-8", "surrogatepass"), e.strip().encode("utf-8", "surrogatepass"))
                mon = [c for c in calls if c["name"] == "monitor"][0]["args"][0]["output"]
                self.assertEqual(mon.encode("utf-8", "surrogatepass"), b"desc:" + e.encode("utf-8", "surrogatepass"))
                self.assertEqual([c["args"][0] for c in calls if c["name"] == "exec_cmd"][0].encode("utf-8", "surrogatepass"),
                                 e.encode("utf-8", "surrogatepass"))
                self.assertEqual(sum(1 for c in calls if c["name"] == "bind"), 1)

    def test_AT13_header_and_edges(self):
        text, _ = self.compile(self.settings(), source="fallback")
        self.assertIn("SHA-256: fallback", text)
        text, _ = self.nc.compile(self.settings(), settings_path=str(self.home / "none.json"))
        self.assertIn("SHA-256: defaults", text)
        # duplicate MAIN
        binds, diags, _ = self.binds([bind("exit", mods=("MAIN", "SUPER"), key="x")])
        self.assertEqual(binds[0][0], "SUPER + x")
        self.assertEqual(diags, [])
        # argument to a no-argument action: ignored with a warning
        binds, diags, _ = self.binds([bind("killactive", "TOPSECRET")])
        self.assertEqual(len(binds), 1)
        self.assertEqual(len(diags), 1)
        # mouse on a wrong action
        binds, diags, _ = self.binds([bind("exec", "cmdtext", flags=("mouse",))])
        self.assertEqual(binds, [])
        self.assertEqual(len(diags), 1)
        # NaN / inf
        mons = [{"match": {"name": "N"}, "scale": float("nan")},
                {"match": {"name": "I"}, "mode": {"width": 1, "height": 1, "refresh": float("inf")}},
                {"match": {"name": "OK"}}]
        text, diags = self.compile(self.settings(monitors=mons))
        self.assertEqual(len(diags), 2)
        out = [c["args"][0]["output"] for c in self.run_stub(text) if c["name"] == "monitor"]
        self.assertEqual(out, ["OK"])
        self.assertNotIn("nan", text)
        self.assertNotIn("inf", text)
        text, diags = self.compile(self.settings(general={"workspaceCount": float("inf")}))
        self.assertEqual(len(diags), 1)
        # no diagnostics leak commands
        s = self.settings(
            keybindings={"mainModifier": "SUPER", "list": [bind("exec", "LEAK1", flags=("mouse",)),
                                                          bind("nope", "LEAK2"), bind("exit", "LEAK3")]},
            startup=[{"command": "LEAK4 'x", "shell": False}])
        _, diags = self.compile(s)
        self.assertEqual(len(diags), 4)
        self.assertNotIn("LEAK", json.dumps(diags))

    def test_AT12_timing(self):
        if os.environ.get("NOVA_SKIP_TIMING") == "1":
            self.skipTest("NOVA_SKIP_TIMING=1")
        items = [bind("exec", f"cmd {i}", key=f"k{i}", flags=("repeat",)) for i in range(500)]
        s = self.settings(keybindings={"mainModifier": "SUPER", "list": items})
        times = []
        for _ in range(10):
            t = time.perf_counter()
            self.compile(s)
            times.append(time.perf_counter() - t)
        self.assertLess(statistics.median(times), 0.3)


class TestWrite(Env):
    def target(self):
        return self.home / ".config" / "hypr" / "nova" / "settings.lua"

    def test_AT10_atomic_and_unchanged(self):
        t = self.target()
        self.assertTrue(self.nc.write("hl.config{}\n", t))
        self.assertEqual(t.read_text(), "hl.config{}\n")
        self.assertEqual(t.stat().st_mode & 0o777, 0o644)
        self.assertEqual([p.name for p in t.parent.iterdir()], ["settings.lua"])
        os.utime(t, (1000, 1000))
        self.assertTrue(self.nc.write("hl.config{}\n", t))
        self.assertEqual(int(t.stat().st_mtime), 1000)
        self.assertTrue(self.nc.write("hl.config{ }\n", t))
        self.assertEqual(t.read_text(), "hl.config{ }\n")

    @NEEDS_LUAC
    def test_AT10_syntax_failure_keeps_old(self):
        t = self.target()
        self.nc.write("-- ok\n", t)
        diags = []
        self.assertFalse(self.nc.write("this is not lua (\n", t, diags))
        self.assertEqual(t.read_text(), "-- ok\n")
        self.assertEqual(diags[0]["level"], "error")
        self.assertEqual([p.name for p in t.parent.iterdir()], ["settings.lua"])

    @NEEDS_LUA
    def test_AT10_runtime_failure_keeps_old(self):
        t = self.target()
        self.nc.write("-- ok\n", t)
        for bad in ("os.execute('true')\n", "error('x')\n", "require('os')\n", "io.open('x')\n"):
            self.assertFalse(self.nc.write(bad, t), bad)
        self.assertEqual(t.read_text(), "-- ok\n")
        self.assertTrue(self.nc.write('hl.bind("a", hl.dsp.exit())\n', t))

    @NEEDS_LUA
    def test_AT10_infinite_loop_times_out(self):
        self.nc.CHECK_TIMEOUT = 1
        self.assertFalse(self.nc.write("while true do end\n", self.target()))
        self.assertFalse(self.target().exists())

    def test_AT10_symlinks(self):
        t = self.target()
        real = self.home / "real"
        real.mkdir()
        t.parent.parent.mkdir(parents=True)
        t.parent.symlink_to(real)
        diags = []
        self.assertFalse(self.nc.write("-- x\n", t, diags))
        self.assertEqual(list(real.iterdir()), [])
        t.parent.unlink()
        t.parent.mkdir()
        (real / "f").write_text("keep")
        t.symlink_to(real / "f")
        self.assertFalse(self.nc.write("-- x\n", t))
        self.assertEqual((real / "f").read_text(), "keep")
        t.unlink()
        # a linked ~/.config is fine
        linked = self.home / "linked"
        shutil.move(str(self.home / ".config"), str(linked))
        (self.home / ".config").symlink_to(linked)
        self.assertTrue(self.nc.write("-- x\n", t))
        self.assertEqual((linked / "hypr" / "nova" / "settings.lua").read_text(), "-- x\n")

    @unittest.skipIf(os.geteuid() == 0, "root ignores permissions")
    def test_AT10_read_only_folder(self):
        t = self.target()
        t.parent.mkdir(parents=True)
        t.parent.chmod(0o555)
        self.addCleanup(t.parent.chmod, 0o755)
        diags = []
        self.assertFalse(self.nc.write("-- x\n", t, diags))
        self.assertEqual(diags[-1]["level"], "error")

    def test_AT10_missing_tools_warn(self):
        saved = os.environ["PATH"]
        os.environ["PATH"] = str(self.home)
        try:
            diags = []
            self.assertTrue(self.nc.write("-- x\n", self.target(), diags))
        finally:
            os.environ["PATH"] = saved
        self.assertEqual([d["level"] for d in diags], ["warning", "warning"])
        self.assertEqual(self.target().read_text(), "-- x\n")


class TestCli(Env):
    def run_cli(self, *args):
        env = dict(os.environ)
        return subprocess.run([sys.executable, "-I", str(CLI), *args], capture_output=True,
                              text=True, env=env, timeout=30)

    def test_AT11_dry_run_and_output(self):
        r = self.run_cli("compile", "--dry-run")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("-- Monitors", r.stdout)
        self.assertIn("SHA-256: defaults", r.stdout)
        self.assertFalse((self.home / ".config" / "hypr").exists())
        out = self.home / "o" / "settings.lua"
        r = self.run_cli("compile", "--output", str(out))
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(out.read_text(), self.run_cli("compile", "--dry-run").stdout)
        r = self.run_cli("compile")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue((self.home / ".config" / "hypr" / "nova" / "settings.lua").is_file())

    def test_AT11_settings_option_and_invalid(self):
        good = self.home / "good.json"
        good.write_text(json.dumps({"version": 2, "general": {"workspaceCount": 2}}))
        r = self.run_cli("compile", "--dry-run", "--settings", str(good))
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stdout.count("hl.workspace_rule"), 2)
        self.assertIn(hashlib.sha256(good.read_bytes()).hexdigest(), r.stdout)
        bad = self.home / "bad.json"
        bad.write_text(json.dumps({"version": 2, "general": {"workspaceCount": 99}}))
        r = self.run_cli("compile", "--dry-run", "--settings", str(bad))
        self.assertEqual(r.returncode, 1)
        self.assertIn("error", r.stderr)
        self.assertIn("SHA-256: fallback", r.stdout)
        # the earlier good file became the last good settings
        self.assertEqual(r.stdout.count("hl.workspace_rule"), 2)
        out = self.home / "fb.lua"
        r = self.run_cli("compile", "--settings", str(bad), "--output", str(out))
        self.assertEqual(r.returncode, 1)
        self.assertTrue(out.exists())

    def test_AT11_usage_and_write_failure(self):
        self.assertEqual(self.run_cli("compile", "--bogus").returncode, 2)
        self.assertEqual(self.run_cli("compile", "extra").returncode, 2)
        real = self.home / "real"
        real.mkdir()
        (self.home / "lnk").symlink_to(real)
        self.assertEqual(self.run_cli("compile", "--output", str(self.home / "lnk" / "s.lua")).returncode, 1)

    def test_AT11_other_subcommands(self):
        self.assertEqual(self.run_cli("defaults").returncode, 0)
        self.assertEqual(self.run_cli("get", "general.workspaceCount").stdout.strip(), "5")
        self.assertEqual(self.run_cli("check").returncode, 0)


if __name__ == "__main__":
    unittest.main()
