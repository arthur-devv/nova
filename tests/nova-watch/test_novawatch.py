"""Tests CR-006: entry file (AT-01..07, AT-20), decisions (AT-08..10, AT-19),
integration with fake commands (AT-11..18, AT-21)."""

import configparser
import os
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
LIB = ROOT / "home" / ".local" / "lib" / "nova"
BIN = ROOT / "home" / ".local" / "bin" / "nova-settings-watch"
ENTRY = ROOT / "home" / ".config" / "hypr" / "hyprland.lua"
SERVICE = ROOT / "home" / ".config" / "systemd" / "user" / "nova-settings-watch.service"
LUA = shutil.which("lua5.4") or shutil.which("lua")
SECRET = "s3cr3t-planted-value"

sys.path.insert(0, str(LIB))
import novawatch  # noqa: E402

FAKE = """#!/bin/sh
d=$(dirname "$0")
n=$(basename "$0")
echo "$n $*" >> "$d/calls.log"
[ -f "$d/$n.sleep" ] && sleep "$(cat "$d/$n.sleep")"
if [ -f "$d/$n.write" ]; then
  while read -r f || [ -n "$f" ]; do mkdir -p "$(dirname "$f")"; echo "$n $$ $(date +%s%N)" > "$f"; done < "$d/$n.write"
fi
exit "$(cat "$d/$n.exit" 2>/dev/null || echo 0)"
"""


class Sandbox:
    """A temporary HOME with fake commands first on PATH."""

    def __init__(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="nova-watch-test-"))
        self.home = self.tmp / "home"
        self.fakes = self.tmp / "fakes"
        self.run_dir = self.tmp / "run"
        for d in (self.home, self.fakes, self.run_dir):
            d.mkdir()
        self.run_dir.chmod(0o700)
        self.hypr = self.home / ".config" / "hypr"
        self.hypr.mkdir(parents=True)
        for name in ("nova-settings", "nova-base", "hyprctl", "systemctl", "notify-send"):
            self.add_fake(self.fakes, name)
        self.settings = self.home / ".config" / "nova" / "settings.json"

    def add_fake(self, folder, name):
        path = Path(folder) / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(FAKE)
        path.chmod(0o755)

    def fake_set(self, name, ext, value):
        (self.fakes / ("%s.%s" % (name, ext))).write_text(str(value))

    def env(self, signature=True, **extra):
        env = {
            "HOME": str(self.home),
            "XDG_CONFIG_HOME": str(self.home / ".config"),
            "XDG_CACHE_HOME": str(self.home / ".cache"),
            "XDG_STATE_HOME": str(self.home / ".local" / "state"),
            "XDG_RUNTIME_DIR": str(self.run_dir),
            "PATH": "%s:/usr/bin:/bin" % self.fakes,
            "PYTHONDONTWRITEBYTECODE": "1",
        }
        if signature:
            env["HYPRLAND_INSTANCE_SIGNATURE"] = "test"
        env.update(extra)
        return env

    def calls(self):
        log = self.fakes / "calls.log"
        return log.read_text().splitlines() if log.exists() else []

    def count(self, prefix):
        return sum(1 for c in self.calls() if c.startswith(prefix))

    def cli(self, *args, **env):
        return subprocess.run([sys.executable, "-I", str(BIN), *args],
                              env=self.env(**env), capture_output=True,
                              text=True, timeout=60)

    def popen(self, *args, **env):
        return subprocess.Popen([sys.executable, "-I", str(BIN), *args],
                                env=self.env(**env), stdout=subprocess.PIPE,
                                stderr=subprocess.PIPE, text=True)

    def cleanup(self):
        shutil.rmtree(self.tmp, ignore_errors=True)


def wait_for(cond, timeout=5.0):
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        if cond():
            return True
        time.sleep(0.02)
    return cond()


class SandboxCase(unittest.TestCase):
    def setUp(self):
        self.sb = Sandbox()
        self.addCleanup(self.sb.cleanup)


# ----------------------------------------------------------- entry file (G)

class EntryFileTests(SandboxCase):
    def lua(self, **env):
        e = self.sb.env(**env)
        return subprocess.run([LUA, str(HERE / "harness.lua"), str(ENTRY)],
                              env=e, capture_output=True, text=True, timeout=30)

    def write_lua(self, rel, text=None):
        path = self.sb.hypr / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        name = rel
        path.write_text(text if text is not None else 'print("loaded %s")\n' % name)
        return path

    def test_at01_luac(self):
        r = subprocess.run(["luac", "-p", str(ENTRY)], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_at02_load_order(self):
        for rel in ("nova/base.lua", "nova/settings.lua", "profile.d/b.lua",
                    "profile.d/B.lua", "profile.d/a.lua", "profile.d/notes.txt",
                    "config/floating-bounds.lua", "config/workspace-swipe.lua", "user.lua"):
            self.write_lua(rel)
        self.write_lua("profile.d/sub/x.lua")
        r = self.lua()
        loaded = [l.split(" ", 1)[1] for l in r.stdout.splitlines() if l.startswith("loaded ")]
        self.assertEqual(loaded, [
            "nova/base.lua", "nova/settings.lua", "profile.d/B.lua", "profile.d/a.lua",
            "profile.d/b.lua", "config/floating-bounds.lua",
            "config/workspace-swipe.lua", "user.lua"])
        self.assertNotIn("bind", r.stdout)

    def test_at03_path(self):
        compat = str(self.sb.home / ".config/hypr/scripts/hypr-compat")
        localbin = str(self.sb.home / ".local/bin")
        r = self.lua(PATH="/x:%s:/y:%s:/z" % (compat, localbin))
        line = [l for l in r.stdout.splitlines() if l.startswith("env PATH ")][0]
        self.assertEqual(line, "env PATH %s:%s:/x:/y:/z" % (compat, localbin))

    def test_at04_error_isolated(self):
        self.write_lua("profile.d/a.lua", 'error("boom")')
        self.write_lua("profile.d/b.lua", "this is not lua (")
        self.write_lua("profile.d/c.lua")
        r = self.lua()
        self.assertIn("nova: %s: " % (self.sb.hypr / "profile.d/a.lua"), r.stderr)
        self.assertIn("boom", r.stderr)
        self.assertIn("nova: %s: " % (self.sb.hypr / "profile.d/b.lua"), r.stderr)
        self.assertIn("loaded profile.d/c.lua", r.stdout)

    def test_at05_emergency(self):
        self.write_lua("nova/base.lua")
        for n in ("nova-settings", "nova-base"):
            self.sb.add_fake(self.sb.home / ".local/bin", n)
            self.sb.fake_set(n, "exit", 1)  # unused: fakes read their own dir
            (self.sb.home / ".local/bin" / (n + ".exit")).write_text("1")
        r = self.lua()
        out = r.stdout
        for keys, disp in (("SUPER + Return", "exec_cmd:kitty"), ("SUPER + Q", "close"),
                           ("SUPER + SHIFT + E", "exit"), ("SUPER + mouse:272", "drag"),
                           ("SUPER + 1", "focus:1"), ("SUPER + 5", "focus:5")):
            self.assertIn("bind %s %s" % (keys, disp), out)
        self.assertIn("on hyprland.start", out)
        self.assertIn("exec notify-send Nova 'Using emergency key bindings: settings could not be loaded.'", out)

    def test_at05_no_notify_send(self):
        for n in ("notify-send",):
            (self.sb.fakes / n).unlink()
        r = self.lua(PATH="%s:/nonexistent" % self.sb.fakes)
        self.assertIn("bind SUPER + Return", r.stdout)
        self.assertNotIn("on hyprland.start", r.stdout)

    def test_at06_generator_creates(self):
        self.write_lua("nova/base.lua")
        gen = self.sb.home / ".local/bin"
        self.sb.add_fake(gen, "nova-settings")
        (gen / "nova-settings.write").write_text(str(self.sb.hypr / "nova/settings.lua"))
        # the fake writes plain text, so replace it with a real Lua writer
        script = gen / "nova-settings"
        script.write_text('#!/bin/sh\necho "$0 $*" >> "%s/gen.log"\nprintf \'print("loaded generated")\\n\' > "%s"\n'
                          % (self.sb.tmp, self.sb.hypr / "nova/settings.lua"))
        r = self.lua()
        self.assertIn("loaded generated", r.stdout)
        self.assertNotIn("bind", r.stdout)
        self.assertIn("compile", (self.sb.tmp / "gen.log").read_text())

    def test_at06_base_generated_with_only_base(self):
        gen = self.sb.home / ".local/bin"
        gen.mkdir(parents=True)
        (gen / "nova-base").write_text(
            '#!/bin/sh\necho "$*" > "%s/base.args"\nmkdir -p "%s"\nprintf \'print("loaded gen-base")\\n\' > "%s"\n'
            % (self.sb.tmp, self.sb.hypr / "nova", self.sb.hypr / "nova/base.lua"))
        (gen / "nova-base").chmod(0o755)
        self.write_lua("nova/settings.lua")
        r = self.lua()
        self.assertIn("loaded gen-base", r.stdout)
        self.assertEqual((self.sb.tmp / "base.args").read_text().strip(), "--only base")

    def test_at07_awkward_names(self):
        name = "it's a $(touch pwned) `x` \"q\".lua"
        path = self.sb.hypr / "profile.d" / name
        path.parent.mkdir(parents=True)
        path.write_text('print("loaded awkward")')
        # a hostile folder name too
        r = self.lua()
        self.assertIn("loaded awkward", r.stdout)
        self.assertFalse(list(self.sb.tmp.rglob("pwned")) and
                         any(p.is_file() and p.stat().st_size == 0 and p.name == "pwned"
                             for p in self.sb.tmp.rglob("pwned")))

    def test_at07_quote_in_home(self):
        weird = self.sb.tmp / "ho'me $x"
        shutil.copytree(self.sb.home, weird, symlinks=True)
        path = weird / ".config/hypr/profile.d/p.lua"
        path.parent.mkdir(parents=True)
        path.write_text('print("loaded in weird home")')
        e = self.sb.env(HOME=str(weird))
        r = subprocess.run([LUA, str(HERE / "harness.lua"), str(ENTRY)],
                           env=e, capture_output=True, text=True, timeout=30)
        self.assertIn("loaded in weird home", r.stdout)


class ServiceTests(unittest.TestCase):
    def test_at20_service(self):
        cp = configparser.ConfigParser(interpolation=None, strict=False)
        cp.optionxform = str
        cp.read(SERVICE)
        s = cp["Service"]
        self.assertEqual(s["Type"], "simple")
        self.assertEqual(s["ExecStart"], "%h/.local/bin/nova-settings-watch")
        self.assertEqual(s["Restart"], "on-failure")
        self.assertEqual(s["RestartSec"], "2")
        self.assertEqual(s["NoNewPrivileges"], "yes")
        self.assertEqual(s["PrivateTmp"], "yes")
        self.assertEqual(cp["Unit"]["PartOf"], "graphical-session.target")
        self.assertEqual(cp["Unit"]["After"], "graphical-session.target")
        self.assertEqual(cp["Install"]["WantedBy"], "graphical-session.target")


# ------------------------------------------------------------ unit (U)

class DecisionTests(unittest.TestCase):
    def test_at08_table(self):
        s = Path("/h/.config/nova/settings.json")
        others = [Path("/h/.config/hypr/aurora-appearance.json"),
                  Path("/h/.config/hypr/config/cursor.conf"),
                  Path("/h/.config/nova/idle.json"),
                  Path("/h/.config/hypr/scripts/quickshell/aurora-theme.json"),
                  Path("/h/.cache/nova/theme/palette.json")]
        self.assertEqual(novawatch.actions_for({s}, s), ["compile"])
        for o in others:
            self.assertEqual(novawatch.actions_for({o}, s), ["base"])
        self.assertEqual(novawatch.actions_for({s, others[0]}, s), ["compile", "base"])
        self.assertEqual(novawatch.actions_for(set(), s), [])

    def test_at09_reload_decision(self):
        d = novawatch.reload_decision
        self.assertEqual(d(["a", "b"], ["a", "b"], "sig"), ("none", None))
        self.assertEqual(d(["a", "b"], ["a", "c"], "sig")[0], "reload")
        self.assertEqual(d([None, "b"], ["a", "b"], "sig")[0], "reload")
        self.assertEqual(d(["a"], ["b"], None),
                         ("skipped", "reload skipped: not inside Hyprland"))
        self.assertEqual(d(["a"], ["b"], "")[0], "skipped")

    def test_at10_rate_limit(self):
        now = [0.0]
        lim = novawatch.ReloadLimiter(lambda: now[0])
        self.assertTrue(lim.request())
        now[0] = 0.5
        self.assertFalse(lim.request())
        self.assertFalse(lim.due())
        self.assertAlmostEqual(lim.seconds_until_due(), 1.5)
        now[0] = 1.9
        self.assertFalse(lim.due())
        now[0] = 2.0
        self.assertTrue(lim.due())
        self.assertFalse(lim.due())  # run once
        self.assertIsNone(lim.seconds_until_due())

    def test_at19_notify_limit(self):
        now = [100.0]
        lim = novawatch.NotifyLimiter(lambda: now[0])
        self.assertTrue(lim.allow())
        now[0] = 129.9
        self.assertFalse(lim.allow())
        now[0] = 130.0
        self.assertTrue(lim.allow())


class SecretTests(SandboxCase):
    def test_at19_no_secret_in_output(self):
        self.sb.settings.parent.mkdir(parents=True)
        self.sb.settings.write_text('{"wifi_password": "%s"}' % SECRET)
        self.sb.fake_set("nova-settings", "exit", 1)
        r = self.sb.cli("--once")
        self.assertEqual(r.returncode, 0)
        self.assertNotIn(SECRET, r.stdout + r.stderr)
        self.assertNotIn(SECRET, "\n".join(self.sb.calls()))
        self.assertEqual(self.sb.count("notify-send"), 1)


# --------------------------------------------------------- integration (I)

class OnceTests(SandboxCase):
    def settings_lua(self):
        return str(self.sb.hypr / "nova" / "settings.lua")

    def test_at11_reload_once(self):
        self.sb.fake_set("nova-settings", "write", self.settings_lua())
        r = self.sb.cli("--once")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(self.sb.count("nova-settings compile"), 1)
        self.assertEqual(self.sb.count("nova-base"), 1)
        self.assertNotIn("--force", " ".join(self.sb.calls()))
        self.assertEqual(self.sb.calls().count("hyprctl reload"), 1)

    def test_at11_no_signature(self):
        self.sb.fake_set("nova-settings", "write", self.settings_lua())
        r = self.sb.cli("--once", signature=False)
        self.assertEqual(r.returncode, 0)
        self.assertEqual(self.sb.count("hyprctl"), 0)
        self.assertIn("reload skipped: not inside Hyprland", r.stdout)

    def test_at12_no_change_no_reload(self):
        r = self.sb.cli("--once")
        self.assertEqual(r.returncode, 0)
        self.assertEqual(self.sb.count("nova-"), 2)
        self.assertEqual(self.sb.count("hyprctl"), 0)

    def test_at13_exit_codes(self):
        self.sb.fake_set("nova-settings", "exit", 1)
        r = self.sb.cli("--once")
        self.assertEqual(r.returncode, 0)
        self.assertIn("warning", r.stdout)
        notes = [c for c in self.sb.calls() if c.startswith("notify-send")]
        self.assertEqual(notes, ["notify-send --app-name Nova Settings problem "
                                 "Settings contain errors; the last good settings are still in use."])
        self.sb.fake_set("nova-base", "exit", 3)
        r = self.sb.cli("--once")
        self.assertEqual(r.returncode, 1)

    def test_at16_hypridle_and_no_reload(self):
        self.sb.fake_set("nova-base", "write", str(self.sb.hypr / "hypridle.conf"))
        self.sb.fake_set("nova-settings", "write", self.settings_lua())
        r = self.sb.cli("--once", "--no-reload")
        self.assertEqual(r.returncode, 0)
        self.assertEqual(self.sb.count("systemctl"), 0)
        self.assertEqual(self.sb.count("hyprctl"), 0)
        r = self.sb.cli("--once")
        self.assertIn("systemctl --user try-restart hypridle.service", self.sb.calls())

    def test_at18_dry_run_and_usage(self):
        r = self.sb.cli("--dry-run")
        self.assertEqual(r.returncode, 0)
        self.assertEqual(self.sb.calls(), [])
        self.assertIn("would run: nova-settings compile", r.stdout)
        self.assertIn("would run: nova-base", r.stdout)
        self.assertEqual(self.sb.cli("--bogus").returncode, 2)
        self.assertEqual(self.sb.cli("--once", "extra").returncode, 2)

    def test_at21_hanging_commands(self):
        self.sb.fake_set("nova-base", "sleep", 30)
        t = time.monotonic()
        r = self.sb.cli("--once", NOVA_WATCH_ACTION_TIMEOUT="0.5")
        self.assertLess(time.monotonic() - t, 10)
        self.assertEqual(r.returncode, 1)
        self.assertIn("action failed: nova-base", r.stdout)
        self.sb.fake_set("nova-base", "sleep", 0)
        self.sb.fake_set("nova-settings", "write", self.settings_lua())
        self.sb.fake_set("hyprctl", "sleep", 30)
        t = time.monotonic()
        r = self.sb.cli("--once", NOVA_WATCH_RELOAD_TIMEOUT="0.5")
        self.assertLess(time.monotonic() - t, 10)
        self.assertEqual(r.returncode, 1)
        self.assertIn("hyprctl reload", r.stdout)


class WatchTests(SandboxCase):
    NO_INOTIFY = False

    def start(self):
        env = {"NOVA_WATCH_NO_INOTIFY": "1"} if self.NO_INOTIFY else {}
        self.proc = self.sb.popen(**env)
        self.addCleanup(self.stop)
        self.assertTrue(wait_for(lambda: self.sb.count("nova-base") >= 1), "startup pass")
        time.sleep(0.3)  # let the watcher reach its wait state

    def stop(self):
        if self.proc.poll() is None:
            self.proc.kill()
        self.proc.communicate()

    def compiles(self):
        return self.sb.count("nova-settings compile")

    def expect_compile(self, n, timeout=5.0):
        self.assertTrue(wait_for(lambda: self.compiles() >= n, timeout),
                        "expected %d compiles, got %d" % (n, self.compiles()))

    def test_at14_detection(self):
        cfg = self.sb.settings.parent
        cfg.mkdir(parents=True)
        self.start()
        base = self.compiles()
        # direct write (creates the file)
        self.sb.settings.write_text("{}")
        self.expect_compile(base + 1)
        time.sleep(0.5)
        self.assertEqual(self.compiles(), base + 1)
        # atomic rename over it
        tmp = cfg / ".settings.tmp"
        tmp.write_text('{"a":1}')
        os.rename(tmp, self.sb.settings)
        self.expect_compile(base + 2)
        # delete, then re-create
        time.sleep(0.5)
        self.sb.settings.unlink()
        self.expect_compile(base + 3)
        time.sleep(0.5)
        self.sb.settings.write_text("{}")
        self.expect_compile(base + 4)
        # a file in a folder that did not exist at start
        before_base = self.sb.count("nova-base")
        palette = self.sb.home / ".cache/nova/theme/palette.json"
        palette.parent.mkdir(parents=True)
        palette.write_text("{}")
        self.assertTrue(wait_for(lambda: self.sb.count("nova-base") > before_base))

    def test_at14_burst(self):
        self.sb.settings.parent.mkdir(parents=True)
        self.start()
        base = self.compiles()
        for i in range(5):
            self.sb.settings.write_text('{"i": %d}' % i)
            time.sleep(0.02)
        self.expect_compile(base + 1)
        time.sleep(1.0)
        self.assertEqual(self.compiles(), base + 1)

    def test_at14_fast_reload(self):
        self.sb.settings.parent.mkdir(parents=True)
        self.start()
        self.sb.fake_set("nova-settings", "write", str(self.sb.hypr / "nova/settings.lua"))
        t = time.monotonic()
        self.sb.settings.write_text("{}")
        self.assertTrue(wait_for(lambda: self.sb.count("hyprctl") >= 1, 3))
        self.assertLess(time.monotonic() - t, 1.5)

    def test_at17_single_instance_and_sigterm(self):
        self.start()
        second = self.sb.cli()
        self.assertEqual(second.returncode, 0)
        self.assertIn("already running", second.stdout)
        self.proc.send_signal(signal.SIGTERM)
        self.assertEqual(self.proc.wait(timeout=5), 0)

    def test_at17_sigint(self):
        self.start()
        self.proc.send_signal(signal.SIGINT)
        self.assertEqual(self.proc.wait(timeout=5), 0)


class PollTests(WatchTests):
    NO_INOTIFY = True

    def test_at15_polling(self):
        self.sb.settings.parent.mkdir(parents=True)
        self.start()
        base = self.compiles()
        self.sb.settings.write_text("{}")
        self.expect_compile(base + 1, timeout=3.0)

    # the inotify-specific timing tests are not meaningful when polling
    test_at14_detection = None
    test_at14_burst = None
    test_at14_fast_reload = None


if __name__ == "__main__":
    unittest.main()
