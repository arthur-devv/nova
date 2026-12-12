"""AT-17: no eval, no shell -c anywhere in the delivered files."""
import re
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SHELL = REPO / "home/.config/hypr/scripts/quickshell"
# The CR-011 deliverables (the repository holds other components too).
DELIVERED = [SHELL / "Shell.qml", *sorted((SHELL / "shell").glob("*")),
             REPO / "home/.local/bin/nova", REPO / "home/.config/hypr/scripts/qs_manager.sh",
             *sorted(Path(__file__).resolve().parent.rglob("*"))]
# Patterns are assembled from pieces so that this file does not match itself.
FORBIDDEN = [re.compile(r"\b" + "ev" + r"al\b"),
             re.compile(r"\b(?:ba|z|da|k)?sh\s+(?:-\w*\s+)*-\w*" + "c" + r"\b"),
             re.compile(r"""["'](?:ba|z|da)?sh["']\s*,\s*["']-\w*""" + "c" + r"""["']""")]


class StaticTests(unittest.TestCase):
    def test_no_eval_or_shell_c(self):
        checked = 0
        for path in DELIVERED:
            if not path.is_file() or "__pycache__" in path.parts or path.name == "test_static.py":
                continue
            try:
                text = path.read_text()
            except UnicodeDecodeError:
                continue
            checked += 1
            for pattern in FORBIDDEN:
                with self.subTest(file=str(path.relative_to(REPO)), pattern=pattern.pattern):
                    self.assertIsNone(pattern.search(text))
        self.assertGreater(checked, 5)


if __name__ == "__main__":
    unittest.main()
