"""CR-029 acceptance tests AT-01..AT-12 (unittest, temporary HOME/XDG trees)."""
import collections
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
INBOX = Path("/mission/inbox")
BIN = REPO / "home/.local/bin"
DATA = REPO / "home/.local/share/nova"


def ref(name, repo_rel):
    p = INBOX / name
    return p if p.exists() else REPO / repo_rel / name


LIB = ref("novasettings.py", "home/.local/lib/nova").parent
sys.path.insert(0, str(LIB))
import novasettings as ns  # noqa: E402
import novacompile as nc  # noqa: E402

PANELS = ref("PanelRegistry.js", "home/.config/hypr/scripts/quickshell/shell")
DEPS = ref("dependencies.tsv", "packages")
RAW = (DATA / "default-settings.json").read_text(encoding="utf-8")
DOC = json.loads(RAW)
BINDS = DOC["keybindings"]["list"]
CLEAN_ENV = {"PATH": "/usr/bin:/bin", "NOVA_LIB_DIR": str(LIB)}


def find(action, argument="", key=None):
    return [b for b in BINDS if b["action"] == action and b["argument"] == argument
            and (key is None or b["key"] == key)]


def run_cli(*args, home, env_extra=None):
    env = dict(CLEAN_ENV, HOME=str(home), XDG_CONFIG_HOME=str(Path(home) / ".config"))
    env.update(env_extra or {})
    return subprocess.run([sys.executable, "-I", str(BIN / "nova-default-settings"), *args],
                          capture_output=True, text=True, env=env, timeout=30)


class T(unittest.TestCase):
    def test_AT01_valid_and_format(self):
        self.assertEqual([d for d in ns.validate(DOC) if d["level"] == "error"], [])
        self.assertEqual(list(DOC), list(ns.DEFAULTS))
        self.assertEqual(DOC["monitors"], [])
        self.assertEqual(DOC["keybindings"]["mainModifier"], "SUPER")
        self.assertEqual(RAW, json.dumps(DOC, indent=2, ensure_ascii=False) + "\n")

    def test_AT02_coverage(self):
        single = [("exec", "kitty"), ("exec", "nova panel toggle applauncher"),
                  ("exec", "nova panel toggle clipboard"), ("exec", "nova panel toggle settings"),
                  ("exec", "nova panel toggle notifications"),
                  ("exec", "nova panel toggle controlcenter"),
                  ("exec", "nova panel toggle windowoverview"), ("exec", "nova-files"),
                  ("killactive", ""), ("togglefloating", ""), ("fullscreen", ""), ("pin", ""),
                  ("exit", ""), ("workspace", "e-1"), ("workspace", "e+1"),
                  ("togglespecialworkspace", "magic"), ("movetoworkspace", "special:magic"),
                  ("exec", "nova-lock"), ("exec", "nova-screenshot"),
                  ("exec", "nova-status volume sink up 5"), ("exec", "nova-status volume sink down 5"),
                  ("exec", "nova-status mute sink toggle"), ("exec", "nova-status mute source toggle"),
                  ("exec", "brightnessctl set 5%+"), ("exec", "brightnessctl set 5%-"),
                  ("exec", "playerctl next"), ("exec", "playerctl previous")]
        for action, arg in single:
            self.assertEqual(len(find(action, arg)), 1, (action, arg))
        self.assertEqual(len(find("exec", "playerctl play-pause")), 2)
        self.assertEqual({b["key"] for b in find("exec", "playerctl play-pause")},
                         {"XF86AudioPlay", "XF86AudioPause"})
        for d in "lrud":
            self.assertEqual(len(find("movefocus", d)), 1)
            self.assertEqual(len(find("movewindow", d)), 1)
        self.assertEqual({b["key"] for b in BINDS if b["action"] in ("movefocus",)},
                         {"Left", "Right", "Up", "Down"})
        for n in range(1, 10):
            self.assertEqual(len(find("workspace", str(n))), 1)
            self.assertEqual(len(find("movetoworkspace", str(n))), 1)
        mouse = [b for b in BINDS if "mouse" in b["flags"]]
        self.assertEqual(sorted((b["key"], b["action"]) for b in mouse),
                         [("mouse:272", "movewindow"), ("mouse:273", "resizewindow")])
        for b in mouse:
            self.assertEqual(b["modifiers"], ["MAIN"])

    def test_AT03_no_duplicates(self):
        ids = [(frozenset("SUPER" if m == "MAIN" else m for m in b["modifiers"]), b["key"])
               for b in BINDS]
        self.assertEqual([k for k, n in collections.Counter(ids).items() if n > 1], [])

    def test_AT04_exit_and_media(self):
        self.assertGreaterEqual(len(find("exit")[0]["modifiers"]), 2)
        media = [b for b in BINDS if b["key"].startswith("XF86")]
        self.assertEqual(len(media), 10)
        for b in media:
            self.assertEqual(b["modifiers"], [])
            self.assertIn("locked", b["flags"])
            if "Volume" in b["key"] or "Brightness" in b["key"]:
                self.assertIn("repeat", b["flags"])
        for b in BINDS:
            if not b["modifiers"]:
                self.assertTrue(b["key"] == "Print" or b["key"].startswith("XF86"))

    def test_AT05_commands(self):
        nova_bins = {p.name for p in BIN.iterdir()} | {p.name for p in (INBOX / "bin").glob("*")}
        known = nova_bins | {"nova", "nova-base", "nova-lock", "nova-paths", "nova-settings",
                             "nova-settings-watch", "nova-status", "nova-theme", "nova-character",
                             "maintain", "aurora-recovery"}
        checks = {line.split("\t")[2] for line in DEPS.read_text().splitlines()
                  if line.strip() and not line.startswith("#") and len(line.split("\t")) > 2}
        for b in BINDS:
            if b["action"] != "exec":
                continue
            self.assertIsNone(re.search(r"[|;&$`<>~]|/home", b["argument"]), b)
            prog = b["argument"].split()[0]
            self.assertTrue(prog in known or prog in checks, prog)

    def test_AT06_panels(self):
        text = PANELS.read_text()
        names = set(re.findall(r'"([a-z][a-z0-9-]*)"', " ".join(re.findall(r"row\(\[([^\]]*)\]", text))))
        for b in BINDS:
            m = re.fullmatch(r"nova panel toggle (\S+)", b["argument"])
            if m:
                self.assertIn(m.group(1), names)

    def test_AT07_startup(self):
        cmds = [e["command"] for e in DOC["startup"]]
        self.assertEqual(set(cmds), {
            "systemctl --user start nova-status.service nova-settings-watch.service",
            "awww-daemon", "nova-wallpaper restore", "nova-shell", "hypridle", "swayosd-server", "nova-clipboard-watch",
            "nova-guide startup"})
        self.assertEqual(len(cmds), 8)
        self.assertLess(cmds.index("awww-daemon"), cmds.index("nova-wallpaper restore"))
        self.assertLess(cmds.index("nova-shell"), cmds.index("nova-guide startup"))
        self.assertTrue(cmds[0].startswith("systemctl --user start"))
        self.assertLess(cmds.index("awww-daemon"), cmds.index("nova-shell"))
        self.assertTrue(all(e["shell"] is False for e in DOC["startup"]))

    def test_AT08_compile(self):
        t0 = time.perf_counter()
        lua, diags = nc.compile(DOC, settings_path="/nonexistent/settings.json", source="defaults")
        self.assertLess(time.perf_counter() - t0, 0.2)
        self.assertEqual([d for d in diags], [])
        luac = shutil.which("luac")
        lua_bin = shutil.which("lua")
        if luac:
            r = subprocess.run([luac, "-p", "-"], input=lua.encode(), capture_output=True)
            self.assertEqual(r.returncode, 0, r.stderr)
        if lua_bin:
            runner = r"""
local src = io.read("a")
local n = 0
local function proxy() return setmetatable({}, {__index=function() return proxy() end,
  __call=function() return proxy() end}) end
local hl = setmetatable({bind=function() n = n + 1 end, on=function(_, f) f() end},
  {__index=function() return proxy() end})
local fn = assert(load(src, "=s", "t", {hl = hl}))
fn()
print(n)
"""
            r = subprocess.run([lua_bin, "-e", runner], input=lua.encode(), capture_output=True)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertEqual(int(r.stdout.strip()), len(BINDS))
        self.assertEqual(lua.count("hl.bind("), len(BINDS))

    def test_region_screenshot(self):
        self.assertEqual(find("exec", "nova-screenshot region", "S")[0]["modifiers"], ["MAIN"])
        self.assertEqual(find("togglespecialworkspace", "magic", "S")[0]["modifiers"], ["MAIN", "CTRL"])
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            scripts = home / ".config/hypr/scripts"
            scripts.mkdir(parents=True)
            for name in ("screenshot-current-monitor.sh", "aurora-screenshot.py"):
                shutil.copy2(REPO / "home/.config/hypr/scripts" / name, scripts)
            for cmd, body in {
                "slurp": 'if [ -z "$BOX" ]; then echo "selection cancelled" >&2; exit 1; fi; echo "$BOX"',
                "grim": 'test "$1" = -g && test "$2" = "$BOX" && echo png > "$3"',
                "wl-copy": 'cat > "$HOME/copy"',
                "notify-send": 'touch "$HOME/error"',
            }.items():
                tool = home / cmd
                tool.write_text("#!/bin/sh\n" + body + "\n")
                tool.chmod(0o755)
            env = {"PATH": tmp + ":/usr/bin:/bin", "HOME": tmp}
            command = [BIN / "nova-screenshot", "region"]
            subprocess.run(command, env=env, check=True, timeout=5)
            self.assertFalse((home / "Pictures").exists())
            self.assertFalse((home / "copy").exists())
            subprocess.run(command, env=dict(env, BOX="-20,180 5200x40"), check=True, timeout=5)
            self.assertEqual((home / "copy").read_bytes(), b"png\n")
            self.assertEqual(len(list((home / "Pictures/Screenshots").glob("*.png"))), 1)
            self.assertFalse((home / "error").exists())

    def test_AT09_wrappers(self):
        expect = {
            "nova-shell": ("quickshell", ["-p", "{H}/.config/hypr/scripts/quickshell/Shell.qml", "x y"]),
            "nova-clipboard-watch": ("python3", ["{H}/.config/hypr/scripts/aurora-clipboard-watchers.py"]),
            "nova-screenshot": (".config/hypr/scripts/screenshot-current-monitor.sh", []),
            "nova-files": ("xdg-open", ["{H}"]),
        }
        for name, (prog, args) in expect.items():
            path = BIN / name
            self.assertEqual(subprocess.run(["bash", "-n", str(path)]).returncode, 0)
            self.assertTrue(os.access(path, os.X_OK))
            with tempfile.TemporaryDirectory() as tmp:
                home = Path(tmp) / "home h"
                fakebin = Path(tmp) / "bin"
                fakebin.mkdir()
                home.mkdir()
                dump = '#!/bin/bash\nprintf "%s\\n" "$0" "$@"\n'
                if prog.startswith(".config"):
                    target = home / prog
                    target.parent.mkdir(parents=True)
                    target.write_text(dump)
                    target.chmod(0o755)
                else:
                    (fakebin / prog).write_text(dump)
                    (fakebin / prog).chmod(0o755)
                env = {"PATH": f"{fakebin}:/usr/bin:/bin", "HOME": str(home)}
                extra = ["x y"] if name == "nova-shell" else []
                r = subprocess.run([str(path), *extra], capture_output=True, text=True, env=env)
                self.assertEqual(r.returncode, 0, r.stderr)
                got = r.stdout.splitlines()[1:]
                self.assertEqual(got, [a.replace("{H}", str(home)) for a in args], name)

    def test_AT10_table(self):
        with tempfile.TemporaryDirectory() as tmp:
            r = run_cli("table", home=tmp)
        self.assertEqual(r.returncode, 0, r.stderr)
        table = (DATA / "keybindings.md").read_text(encoding="utf-8")
        self.assertEqual(r.stdout, table)
        rows = [l for l in table.splitlines() if l.startswith("| ") and l != "| Keys | Does |"]
        self.assertEqual(len(rows), len(BINDS))
        self.assertEqual(len(set(rows)), len(rows))
        for g in ("Apps & panels", "Windows", "Workspaces", "Mouse", "Session", "Media"):
            self.assertIn(f"## {g}", table)

    def test_AT11_install(self):
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / ".config/nova/settings.json"
            p = run_cli("print", home=tmp)
            self.assertEqual(p.stdout, RAW)
            r = run_cli("install", home=tmp)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertEqual(target.read_text(), RAW)
            self.assertEqual(stat.S_IMODE(target.stat().st_mode), 0o600)
            target.write_text("{\"mine\": 1}")
            r = run_cli("install", home=tmp)
            self.assertEqual(r.returncode, 0)
            self.assertTrue(r.stdout.strip())
            self.assertEqual(target.read_text(), "{\"mine\": 1}")
            r = run_cli("install", "--force", home=tmp)
            self.assertEqual(r.returncode, 0, r.stderr)
            backups = list(target.parent.glob("settings.json.nova-backup-*"))
            self.assertEqual(len(backups), 1)
            self.assertRegex(backups[0].name, r"\.nova-backup-\d{8}-\d{6}$")
            self.assertEqual(backups[0].read_text(), "{\"mine\": 1}")
            self.assertEqual(target.read_text(), RAW)
            self.assertEqual(stat.S_IMODE(target.stat().st_mode), 0o600)
            for args in ([], ["bogus"], ["install", "--x"], ["print", "x"]):
                self.assertEqual(run_cli(*args, home=tmp).returncode, 2, args)

    @unittest.skipIf(os.geteuid() == 0, "root ignores permissions")
    def test_AT11b_unwritable(self):
        with tempfile.TemporaryDirectory() as tmp:
            cfg = Path(tmp) / ".config/nova"
            cfg.mkdir(parents=True)
            cfg.chmod(0o500)
            try:
                self.assertEqual(run_cli("install", home=tmp).returncode, 1)
            finally:
                cfg.chmod(0o700)

    def test_AT12_no_personal_data(self):
        files = [DATA / "default-settings.json", DATA / "keybindings.md"] + \
                [BIN / n for n in ("nova-shell", "nova-clipboard-watch", "nova-screenshot",
                                   "nova-files", "nova-default-settings")]
        # the test files themselves hold the patterns, so they are not scanned
        user = os.environ.get("USER", "")
        for f in files:
            text = f.read_text(encoding="utf-8")
            self.assertIsNone(re.search(r"/home/[A-Za-z]|/Users/|/root/", text), f)
            self.assertIsNone(re.search(r"[\w.+-]+@(?!nova\.invalid)[\w-]+\.\w+", text), f)
            if user and user.lower() != "nova" and len(user) > 2:  # "nova" is the product name
                self.assertNotIn(user, text, f)
        self.assertIsNone(re.search(r"\b(DP|HDMI|eDP)-\d", RAW))


if __name__ == "__main__":
    unittest.main(verbosity=2)
