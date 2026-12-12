"""AT-12: run tst_novastatus.qml inside quickshell (headless) and report each step."""
import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from support import HERE, REPO

QML = REPO / "home/.config/hypr/scripts/quickshell/NovaStatus.qml"


@unittest.skipUnless(shutil.which("quickshell"), "quickshell is not installed")
class TestNovaStatusQml(unittest.TestCase):
    def test_at12_singleton(self):  # AT-12
        tmp = Path(tempfile.mkdtemp(prefix="novastatus-qml-"))
        self.addCleanup(shutil.rmtree, tmp, True)
        xdg = tmp / "xdg"
        (xdg / "nova" / "status").mkdir(parents=True, mode=0o700)
        os.chmod(xdg, 0o700)
        config = tmp / "cfg"
        config.mkdir()
        shutil.copy(QML, config / "NovaStatus.qml")
        shutil.copy(HERE / "tst_novastatus.qml", config / "shell.qml")
        env = {"PATH": os.environ["PATH"], "HOME": str(tmp / "home"), "XDG_RUNTIME_DIR": str(xdg),
               "QT_QPA_PLATFORM": "offscreen", "NO_COLOR": "1"}
        result = subprocess.run(["quickshell", "-p", str(config), "-n", "--no-color"], env=env,
                                cwd=str(tmp), capture_output=True, text=True, timeout=90)
        output = result.stdout + result.stderr
        steps = re.findall(r"TEST (PASS|FAIL) (.*)", output)
        self.assertTrue(steps, output[-2000:])
        failed = [text for kind, text in steps if kind == "FAIL"]
        self.assertEqual(failed, [], output[-3000:])
        self.assertIn("TEST DONE failures=0", output)
        self.assertGreaterEqual(len(steps), 12)
        # one warning of ours per minute at most while the service is missing
        self.assertLessEqual(output.count("NovaStatus: cannot reach"), 1)


if __name__ == "__main__":
    unittest.main()
