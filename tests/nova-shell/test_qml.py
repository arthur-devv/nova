"""Q-level tests (AT-02..13, 18..21): run headless quickshell harnesses."""
import os
import re
import shutil
import subprocess
import tempfile
import threading
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
SHELL = REPO / "home/.config/hypr/scripts/quickshell"
# CR-007 singletons and DesktopNavigation are existing files, not delivered here.
SUPPORT_DIRS = [Path(p) for p in filter(None, [
    os.environ.get("NOVA_SHELL_SUPPORT"), str(SHELL), "/mission/inbox"])]
SUPPORT_FILES = ["DesktopNavigation.qml", "NovaScale.qml", "NovaColors.qml", "NovaThemeLogic.js"]
RESULT = re.compile(r"RESULT (\S+) (PASS|FAIL)(.*)")


def find_support(name):
    for d in SUPPORT_DIRS:
        if (d / name).exists():
            return d / name
    raise FileNotFoundError(name)


def build_shell(root: Path):
    """Test shell folder: real sources symlinked, stub panels and parts added."""
    shell = root / "shell"
    (shell / "shell").mkdir(parents=True)
    (shell / "real").mkdir()
    for name in SUPPORT_FILES:
        os.symlink(find_support(name), shell / name)
    os.symlink(SHELL / "Shell.qml", shell / "Shell.qml")
    os.symlink(SHELL / "shell/PanelHost.qml", shell / "shell/PanelHost.qml")
    os.symlink(SHELL / "shell/NotificationStore.qml", shell / "shell/NotificationStore.qml")
    os.symlink(SHELL / "shell/PanelRegistry.js", shell / "real/PanelRegistry.js")
    shutil.copy(HERE / "qml/PanelRegistry.js", shell / "shell/PanelRegistry.js")
    shutil.copy(HERE / "qml/Check.qml", shell / "Check.qml")
    shutil.copytree(HERE / "qml/stubs", shell / "stubs")
    for f in ("tst_host.qml", "tst_shell.qml"):
        shutil.copy(HERE / f, shell / f)
    return shell


def run_harness(shell: Path, entry: str, home: Path, timeout=40):
    env = dict(os.environ, QT_QPA_PLATFORM="offscreen", HOME=str(home),
               XDG_CONFIG_HOME=str(home / "cfg"), XDG_CACHE_HOME=str(home / "cache"),
               XDG_STATE_HOME=str(home / "state"), XDG_RUNTIME_DIR=str(home / "run"))
    (home / "run").mkdir(exist_ok=True, mode=0o700)
    proc = subprocess.Popen(["quickshell", "-n", "-p", str(shell / entry)], env=env,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    lines = []
    watchdog = threading.Timer(timeout, proc.kill)
    watchdog.start()
    try:
        for line in proc.stdout:
            lines.append(re.sub(r"\x1b\[[0-9;]*m", "", line.rstrip("\n")))
            if "RESULT DONE" in line:
                break
    finally:
        watchdog.cancel()
        proc.terminate()
        try:
            proc.wait(5)
        except subprocess.TimeoutExpired:
            proc.kill()
        proc.stdout.close()
    return lines


def results(lines):
    out = {}
    for line in lines:
        m = RESULT.search(line)
        if m and m.group(1) != "DONE":
            out[m.group(1)] = (m.group(2), m.group(3).strip())
    return out


class WorkspaceDispatch(unittest.TestCase):
    def test_installed_helper_path(self):
        with tempfile.TemporaryDirectory() as directory:
            home = Path(directory)
            shell = home / ".config/hypr/scripts/quickshell"
            shell.mkdir(parents=True)
            shutil.copy(SHELL / "HyprDispatch.qml", shell)
            (shell / "check.qml").write_text("""
import QtQuick
import Quickshell
ShellRoot {
    Component.onCompleted: {
        console.log("RESULT DONE", JSON.stringify(HyprDispatch.argvFor(["workspace 2"])))
    }
}
""")
            lines = run_harness(shell, "check.qml", home, timeout=5)
            wrapper = shell.parent / "hypr-compat/hyprctl"
            self.assertIn(f'RESULT DONE ["{wrapper}","dispatch","workspace","2"]', "\n".join(lines))


class QmlHarness:
    entry = ""
    expected_prefixes = ()

    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp(prefix="nova-shell-test-"))
        shell = build_shell(cls.tmp)
        if cls.entry == "tst_shell.qml":
            shutil.copytree(HERE / "qml/parts", shell, dirs_exist_ok=True)
        cls.lines = run_harness(shell, cls.entry, cls.tmp)
        cls.results = results(cls.lines)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    def test_completed(self):
        self.assertTrue(any("RESULT DONE" in l for l in self.lines), "\n".join(self.lines[-20:]))

    def test_checks(self):
        self.assertTrue(self.results, "no results\n" + "\n".join(self.lines[-20:]))
        for key in sorted(self.results):
            with self.subTest(key):
                status, detail = self.results[key]
                self.assertEqual(status, "PASS", detail)

    def between(self, start, end):
        i = next(n for n, l in enumerate(self.lines) if "MARK " + start in l)
        j = next(n for n, l in enumerate(self.lines) if "MARK " + end in l)
        return self.lines[i + 1:j]


class HostTests(QmlHarness, unittest.TestCase):
    entry = "tst_host.qml"

    def test_expected_ids_ran(self):
        for prefix in ("AT-02", "AT-03", "AT-04", "AT-05", "AT-06", "AT-07", "AT-08", "AT-09",
                       "AT-10", "AT-11", "AT-12", "AT-18", "AT-19", "AT-21"):
            self.assertTrue(any(k.startswith(prefix) for k in self.results), prefix)

    def test_at06_no_warning(self):
        self.assertEqual([l for l in self.between("AT-06 start", "AT-06 end") if "WARN" in l or "ERROR" in l], [])

    def test_at07_logged_once_per_name(self):
        logs = [l for l in self.between("AT-07 start", "AT-07 end") if "nova-shell:" in l]
        self.assertEqual(len([l for l in logs if 'panel "wallpaper" is not installed' in l]), 1, logs)
        self.assertEqual(len([l for l in logs if 'panel "tray" is not installed' in l]), 1, logs)
        self.assertEqual(len([l for l in logs if "unknown panel" in l]), 1, logs)


class ShellTests(QmlHarness, unittest.TestCase):
    entry = "tst_shell.qml"

    def test_at13_missing_parts_logged_once(self):
        for part in ("AuroraDock", "WorkspaceFollow", "NotificationHistory"):
            n = len([l for l in self.lines if 'nova-shell: part "%s" is not available' % part in l])
            self.assertEqual(n, 1, part)
        for part in ("BarHealth", "bar/Bar", "NotificationStore", "PanelHost"):
            self.assertFalse(any('part "%s"' % part in l for l in self.lines), part)


if __name__ == "__main__":
    unittest.main()
