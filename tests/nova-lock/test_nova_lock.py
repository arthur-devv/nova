"""CR-015 integration tests for `nova-lock` (AT-09, AT-10, AT-11, AT-16) and
static checks (AT-12).  A fake `quickshell` first on PATH stands in for the locker."""
import os
import pathlib
import shutil
import stat
import subprocess
import sys
import tempfile
import time
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "home/.local/bin/nova-lock"
SHELL = ROOT / "home/.config/hypr/scripts/quickshell"
# stand-in for Nova Paths (CR-001) when it is not installed next to the script
PATHS_DIR = os.environ.get("NOVA_PATHS_DIR", "/mission/inbox")

FAKE = """#!/bin/sh
echo "$@" >> "$FAKE_DIR/calls"
echo $$ > "$FAKE_DIR/pid"
while [ ! -e "$FAKE_DIR/stop" ]; do sleep 0.05; done
exit "$(cat "$FAKE_DIR/stop")"
"""


class NovaLockCase(unittest.TestCase):
    def setUp(self):
        self.tmp = pathlib.Path(tempfile.mkdtemp(prefix="nova-lock-test-"))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.fake_dir = self.tmp / "fake"
        self.fake_dir.mkdir()
        bindir = self.tmp / "bin"
        bindir.mkdir()
        exe = bindir / "quickshell"
        exe.write_text(FAKE)
        exe.chmod(0o755)
        self.run_dir = self.tmp / "run"
        self.run_dir.mkdir(mode=0o700)
        os.chmod(self.run_dir, 0o700)
        self.env = {
            "PATH": f"{bindir}:/usr/bin:/bin",
            "HOME": str(self.tmp / "home"),
            "XDG_RUNTIME_DIR": str(self.run_dir),
            "XDG_STATE_HOME": str(self.tmp / "state"),
            "XDG_CACHE_HOME": str(self.tmp / "cache"),
            "XDG_CONFIG_HOME": str(self.tmp / "config"),
            "WAYLAND_DISPLAY": "wayland-test",
            "FAKE_DIR": str(self.fake_dir),
            "PYTHONPATH": PATHS_DIR,
        }
        self.addCleanup(self.kill_fake)
        self.addCleanup(self.stop_fake, 0)

    def nova_lock(self, *args, timeout=20, env=None):
        return subprocess.run([sys.executable, str(SCRIPT), *args], env=env or self.env,
                              capture_output=True, text=True, timeout=timeout)

    def stop_fake(self, code):
        (self.fake_dir / "stop").write_text(str(code))

    def kill_fake(self):
        pid = self.fake_dir / "pid"
        if pid.exists():
            subprocess.run(["pkill", "-KILL", "-P", pid.read_text().strip()], check=False)
        # nova-lock detaches its supervisor, which would restart the fake after
        # the temporary folder is gone: end every process of this test, found by
        # the test's own FAKE_DIR in its environment.
        marker = f"FAKE_DIR={self.fake_dir}".encode()
        for proc in pathlib.Path("/proc").iterdir():
            if not proc.name.isdigit() or int(proc.name) == os.getpid():
                continue
            try:
                if marker in (proc / "environ").read_bytes().split(b"\0"):
                    os.kill(int(proc.name), 9)
            except (OSError, ValueError):
                pass

    def wait_for(self, predicate, timeout=10):
        end = time.time() + timeout
        while time.time() < end:
            if predicate():
                return True
            time.sleep(0.05)
        return False

    def calls(self):
        f = self.fake_dir / "calls"
        return f.read_text().splitlines() if f.exists() else []

    def privacy(self):
        f = self.run_dir / "quickshell/notification-privacy/state"
        return f.read_text() if f.exists() else None

    def status(self):
        return self.nova_lock("--status").stdout.strip()


class TestStart(NovaLockCase):
    def test_AT09_single_instance_and_status(self):
        self.assertEqual(self.status(), "unlocked")
        started = time.time()
        first = self.nova_lock()
        self.assertEqual(first.returncode, 0, first.stderr)
        self.assertLess(time.time() - started, 3)
        self.assertTrue(self.wait_for(lambda: len(self.calls()) == 1))
        self.assertIn("LockMain.qml", self.calls()[0])
        self.assertEqual(self.status(), "locked")
        second = self.nova_lock()
        self.assertEqual(second.returncode, 0)
        time.sleep(0.4)
        self.assertEqual(len(self.calls()), 1)
        self.stop_fake(0)
        self.assertTrue(self.wait_for(lambda: self.status() == "unlocked"))

    def test_AT10_wait_returns_with_status(self):
        for code in (0, 3):
            with self.subTest(code=code):
                (self.fake_dir / "stop").unlink(missing_ok=True)
                proc = subprocess.Popen([sys.executable, str(SCRIPT), "--wait"], env=self.env,
                                        stdout=subprocess.PIPE, stderr=subprocess.PIPE)
                self.assertTrue(self.wait_for(lambda: self.status() == "locked"))
                time.sleep(0.3)
                self.assertIsNone(proc.poll())
                self.stop_fake(code)
                self.assertEqual(proc.wait(timeout=10), code)
                proc.stdout.close(); proc.stderr.close()
                (self.fake_dir / "calls").unlink(missing_ok=True)

    def test_wait_when_already_running(self):
        self.nova_lock()
        self.assertTrue(self.wait_for(lambda: self.status() == "locked"))
        proc = subprocess.Popen([sys.executable, str(SCRIPT), "--wait"], env=self.env)
        time.sleep(0.4)
        self.assertIsNone(proc.poll())
        self.stop_fake(0)
        self.assertEqual(proc.wait(timeout=10), 0)
        self.assertEqual(len(self.calls()), 1)

    def test_AT11_no_wayland(self):
        env = dict(self.env)
        del env["WAYLAND_DISPLAY"]
        for args in ((), ("--wait",)):
            result = self.nova_lock(*args, env=env)
            self.assertEqual(result.returncode, 1)
            self.assertTrue(result.stderr.strip())
        self.assertEqual(self.calls(), [])

    def test_usage_error(self):
        self.assertEqual(self.nova_lock("--bogus").returncode, 2)


class TestPrivacy(NovaLockCase):
    def test_AT16_privacy_state(self):
        self.assertIsNone(self.privacy())
        self.nova_lock()
        self.assertTrue(self.wait_for(lambda: self.privacy() == "1"))
        folder = self.run_dir / "quickshell/notification-privacy"
        self.assertEqual(stat.S_IMODE(folder.stat().st_mode), 0o700)
        self.stop_fake(0)
        self.assertTrue(self.wait_for(lambda: self.privacy() == "0"))
        self.assertEqual([p.name for p in folder.iterdir()], ["state"])  # no temp leftovers

    def test_AT16_atomic_replace(self):
        src = SCRIPT.read_text()
        self.assertIn("os.replace(", src)
        self.assertIn("mkstemp(prefix=\".state.\", dir=folder)", src)

    def test_AT16_crash_keeps_state_and_restarts(self):
        self.nova_lock()
        self.assertTrue(self.wait_for(lambda: self.privacy() == "1"))
        self.assertTrue(self.wait_for(lambda: (self.fake_dir / "pid").exists()))
        pid = (self.fake_dir / "pid").read_text().strip()
        subprocess.run(["kill", "-KILL", pid], check=True)
        self.assertTrue(self.wait_for(lambda: self.status() == "unlocked"))
        self.assertEqual(self.privacy(), "1")
        (self.fake_dir / "calls").unlink()
        self.nova_lock()
        self.assertTrue(self.wait_for(lambda: len(self.calls()) == 1))
        self.assertEqual(self.status(), "locked")

    def test_nonzero_exit_keeps_state(self):
        self.nova_lock()
        self.assertTrue(self.wait_for(lambda: self.privacy() == "1"))
        self.stop_fake(2)
        self.assertTrue(self.wait_for(lambda: self.status() == "unlocked"))
        self.assertEqual(self.privacy(), "1")


class TestStatic(unittest.TestCase):
    FILES = [SCRIPT, *sorted((SHELL / "lock").glob("*")), SHELL / "LockMain.qml"]

    def test_AT12_session_lock_and_pam(self):
        shell = (SHELL / "lock/LockShell.qml").read_text()
        self.assertIn("WlSessionLock {", shell)
        self.assertIn("locked: root.locked", shell)
        auth = (SHELL / "lock/LockAuth.qml").read_text()
        self.assertIn("PamContext {", auth)
        self.assertIn('config: "desktop-lock"', auth)
        self.assertIn('Qt.resolvedUrl("../pam")', auth)

    def test_AT12_no_shell_strings(self):
        for path in self.FILES:
            text = path.read_text()
            for bad in ("bash -c", "sh -c", "eval", "shell=True", "os.system"):
                self.assertNotIn(bad, text, f"{bad!r} in {path.name}")

    def test_no_personal_data(self):
        for path in self.FILES:
            self.assertNotIn("/home/", path.read_text(), path.name)


if __name__ == "__main__":
    unittest.main()
