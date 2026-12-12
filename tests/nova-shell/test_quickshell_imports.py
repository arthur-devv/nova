"""Quickshell resolves a folder's own QML types only when the import graph
from Shell.qml reaches that folder, and a component created from a file://
URL loses the shell's singletons. These checks keep the shell loadable under
real Quickshell, which the offscreen Qt tests cannot show."""
import re
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SHELL = REPO / "home/.config/hypr/scripts/quickshell"
IMPORT = re.compile(r'^import "([^"]+)"(?: as \w+)?$', re.M)


def shell_imports():
    return [d for d in IMPORT.findall((SHELL / "Shell.qml").read_text()) if not d.endswith(".js")]


class QuickshellImportTests(unittest.TestCase):
    def test_imported_folders_hold_qml(self):
        # Importing a folder without QML files fails the whole configuration.
        for folder in shell_imports():
            with self.subTest(folder=folder):
                self.assertTrue(any((SHELL / folder).glob("*.qml")), folder)

    def test_part_and_panel_folders_are_imported(self):
        shell = (SHELL / "Shell.qml").read_text()
        registry = (SHELL / "shell/PanelRegistry.js").read_text()
        sources = re.findall(r'source: *"([a-z]+)/[A-Za-z]+\.qml"', shell)
        sources += re.findall(r'setSource\("([a-z]+)/', shell)
        sources += re.findall(r'"([a-z]+)/[A-Za-z]+\.qml"', registry)
        imported = set(shell_imports())
        self.assertTrue(sources)
        for folder in sorted(set(sources)):
            with self.subTest(folder=folder):
                self.assertIn(folder, imported)

    def test_panel_host_loads_relative_to_itself(self):
        host = (SHELL / "shell/PanelHost.qml").read_text()
        self.assertIn('property string shellFolder: ""', host)
        self.assertNotIn('shellFolder: Qt.resolvedUrl', host)

    def test_bar_uses_folder_qualified_parts(self):
        bar = (SHELL / "bar/BarContent.qml").read_text()
        for name in re.findall(r"\bShell\.([A-Z]\w+)", bar):
            with self.subTest(type=name):
                self.assertTrue((SHELL / f"{name}.qml").exists() or (SHELL / f"{name}.js").exists(), name)


if __name__ == "__main__":
    unittest.main()
