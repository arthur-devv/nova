"""AT-14, AT-15, AT-16, AT-22: the nova command and the qs_manager.sh wrapper, with fakes."""
import os
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
NOVA = REPO / "home/.local/bin/nova"
WRAPPER = REPO / "home/.config/hypr/scripts/qs_manager.sh"

FAKE_QUICKSHELL = """#!/usr/bin/env bash
: "${FAKE_LOG:?}"
{ printf 'CALL\\n'; for a in "$@"; do printf '%s\\n' "$a"; done; } >> "$FAKE_LOG"
case "${FAKE_MODE-}" in
  fail) exit 1 ;;
  hang) exec sleep 30 ;;
esac
echo "${FAKE_OUTPUT-}"
"""
FAKE_NOVA = """#!/usr/bin/env bash
{ printf 'CALL\\n'; for a in "$@"; do printf '%s\\n' "$a"; done; } >> "$FAKE_LOG"
"""


class Sandbox:
    def __init__(self):
        self.tmp = tempfile.TemporaryDirectory()
        root = Path(self.tmp.name)
        self.home = root / "home"
        self.home.mkdir()
        self.bin = root / "bin"
        self.bin.mkdir()
        self.log = root / "calls.log"
        self.work = root / "work"       # cwd; commands must not create files here
        self.work.mkdir()

    def fake(self, name, body):
        path = self.bin / name
        path.write_text(body)
        path.chmod(0o755)

    def run(self, cmd, **extra):
        env = {"PATH": "%s:/usr/bin:/bin" % self.bin, "HOME": str(self.home), "FAKE_LOG": str(self.log)}
        env.update(extra)
        return subprocess.run(cmd, env=env, cwd=self.work, capture_output=True, text=True, timeout=20)

    def calls(self):
        if not self.log.exists():
            return []
        out, cur = [], None
        for line in self.log.read_text().split("\n")[:-1]:
            if line == "CALL":
                cur = []
                out.append(cur)
            else:
                cur.append(line)
        return out

    def close(self):
        self.tmp.cleanup()


class NovaCommandTests(unittest.TestCase):
    def setUp(self):
        self.sb = Sandbox()
        self.sb.fake("quickshell", FAKE_QUICKSHELL)
        self.shell_file = str(self.sb.home / ".config/hypr/scripts/quickshell/Shell.qml")
        self.addCleanup(self.sb.close)

    def expect(self, args, call_tail):
        r = self.sb.run([str(NOVA)] + args)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.sb.calls(), [["-p", self.shell_file, "ipc", "call"] + call_tail])
        return r

    def test_at14_toggle(self):
        self.expect(["panel", "toggle", "network", "wifi"], ["panels", "toggle", "network", "wifi"])

    def test_at14_open_without_argument(self):
        self.expect(["panel", "open", "settings"], ["panels", "open", "settings", ""])

    def test_at14_simple_commands(self):
        cases = {("panel", "close"): ["panels", "close"], ("panel", "back"): ["panels", "back"],
                 ("panel", "active"): ["panels", "active"], ("reload",): ["main", "forceReload"],
                 ("ping",): ["main", "ping"]}
        for args, tail in cases.items():
            with self.subTest(args):
                self.sb.log.unlink(missing_ok=True)
                self.expect(list(args), tail)

    def test_at14_prints_output(self):
        r = self.sb.run([str(NOVA), "panel", "active"], FAKE_OUTPUT="settings")
        self.assertEqual(r.stdout.strip(), "settings")

    def test_at15_validation(self):
        for args in (["panel", "open", "bad name"], ["panel", "open", "Upper"], ["panel", "open", ""],
                     ["panel", "open", "a" * 33], ["panel", "open", "-x"],
                     ["panel", "open", "network", "line\nbreak"], ["panel", "open", "network", "tab\t"],
                     ["panel", "open", "network", "x" * 300], ["panel", "open", "a", "b", "c"],
                     ["panel", "close", "x"], ["panel", "nonsense"], ["bogus"], ["panel"]):
            with self.subTest(args):
                r = self.sb.run([str(NOVA)] + args)
                self.assertEqual(r.returncode, 2, r.stderr)
                self.assertEqual(self.sb.calls(), [])

    def test_at15_limits_accepted(self):
        self.expect(["panel", "open", "a" * 32, "x" * 256], ["panels", "open", "a" * 32, "x" * 256])

    def test_at15_failure(self):
        r = self.sb.run([str(NOVA), "ping"], FAKE_MODE="fail")
        self.assertEqual(r.returncode, 1)
        self.assertNotEqual(r.stderr.strip(), "")

    def test_at15_hang(self):
        start = time.monotonic()
        r = self.sb.run([str(NOVA), "ping"], FAKE_MODE="hang")
        elapsed = time.monotonic() - start
        self.assertEqual(r.returncode, 1)
        self.assertGreater(elapsed, 2.5)
        self.assertLess(elapsed, 8)

    def test_missing_quickshell(self):
        (self.sb.bin / "quickshell").unlink()
        r = self.sb.run([sys.executable, str(NOVA), "ping"], PATH=str(self.sb.bin))
        self.assertEqual(r.returncode, 1)

    def test_at22_help_and_usage(self):
        r = self.sb.run([str(NOVA), "--help"])
        self.assertEqual(r.returncode, 0)
        self.assertIn("nova panel open", r.stdout)
        self.assertEqual(self.sb.run([str(NOVA)]).returncode, 2)
        self.assertEqual(self.sb.calls(), [])


class WrapperTests(unittest.TestCase):
    def setUp(self):
        self.sb = Sandbox()
        self.sb.fake("nova", FAKE_NOVA)
        self.addCleanup(self.sb.close)

    def test_at16_mapping(self):
        cases = [(["open", "music"], ["panel", "open", "music"]),
                 (["toggle", "network", "wifi"], ["panel", "toggle", "network", "wifi"]),
                 (["close", "all"], ["panel", "close"]), (["close"], ["panel", "close"])]
        for args, expected in cases:
            with self.subTest(args):
                self.sb.log.unlink(missing_ok=True)
                r = self.sb.run([str(WRAPPER)] + args)
                self.assertEqual(r.returncode, 0, r.stderr)
                self.assertEqual(self.sb.calls(), [expected])

    def test_at16_hostile_argument(self):
        arg = "$(touch x) `touch y` ; touch z  two spaces"
        r = self.sb.run([str(WRAPPER), "open", "music", arg])
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.sb.calls(), [["panel", "open", "music", arg]])
        self.assertEqual(os.listdir(self.sb.work), [])

    def test_at16_bad_usage(self):
        for args in (["bogus"], [], ["open"], ["close", "x"], ["open", "a", "b", "c"]):
            with self.subTest(args):
                r = self.sb.run([str(WRAPPER)] + args)
                self.assertEqual(r.returncode, 2)
        self.assertEqual(self.sb.calls(), [])


if __name__ == "__main__":
    unittest.main()
