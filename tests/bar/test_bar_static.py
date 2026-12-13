"""Static checks of the delivered bar files (AT-11, AT-13, AT-18 structure).

PanelWindow needs a Wayland layer-shell backend, which does not exist in the
headless sandbox, so the window properties are checked in the source.
"""
import pathlib
import re
import unittest

BAR = pathlib.Path(__file__).resolve().parents[2] / "home/.config/hypr/scripts/quickshell/bar"
FILES = sorted(p for p in BAR.iterdir() if p.suffix in (".qml", ".js"))


def source(name):
    return (BAR / name).read_text(encoding="utf-8")


class StaticChecks(unittest.TestCase):
    def test_files_present(self):
        names = {p.name for p in FILES}
        for need in ("Bar.qml", "BarContent.qml", "BarLogic.js"):
            self.assertIn(need, names)

    def test_AT13_no_processes(self):
        for p in FILES:
            text = p.read_text(encoding="utf-8")
            for bad in ("Process", "execDetached", "bash", "sh -c", "eval("):
                self.assertNotIn(bad, text, f"{p.name} contains {bad}")

    def test_AT13_timers(self):
        # Timers must not be faster than 1 s; the clock timer (interval taken
        # from msToNextMinute, single shot) is the only exception.
        for p in FILES:
            text = p.read_text(encoding="utf-8")
            for m in re.finditer(r"\bTimer\s*\{(.*?)\n\s*\}", text, re.S):
                body = m.group(1)
                if "clockTimer" in body:
                    self.assertIn("repeat: false", body)
                    continue
                num = re.search(r"interval:\s*(\d+)", body)
                self.assertTrue(num and int(num.group(1)) >= 1000, f"{p.name}: {body[:60]}")

    def test_AT11_window(self):
        text = source("Bar.qml")
        self.assertRegex(text, r"PanelWindow\s*\{")
        self.assertIn("screen: Shell.BarDisplay.screen", text)
        self.assertIn("visible: Shell.BarDisplay.screen !== null", text)
        self.assertRegex(text, r"anchors\s*\{\s*bottom: true;\s*left: true;\s*right: true\s*\}")
        self.assertIn("implicitHeight: Shell.NovaScale.px(46)", text)
        self.assertNotIn("densityFactor", text)
        self.assertIn("exclusiveZone: implicitHeight", text)
        self.assertNotRegex(text, r"anchors\s*\{[^}]*\btop: true;\s*left: true;\s*right: true\s*\}\s*\n\s*implicitHeight")
        self.assertIn("WlrLayer.Top", text)
        self.assertIn('namespace: "nova-bar"', text)
        self.assertIn("WlrKeyboardFocus.None", text)
        self.assertIn("property var notifModel", text)

    def test_health_tracks_bar_namespace(self):
        namespace = re.search(r'WlrLayershell.namespace: "([^"]+)"', source("Bar.qml")).group(1)
        self.assertIn(f'layer.namespace === "{namespace}"', (BAR.parent / "BarHealth.qml").read_text())

    def test_AT01_separator_at_top_edge(self):
        text = source("Bar.qml")
        m = re.search(r'id: topLine.*?\n    \}', text, re.S)
        self.assertTrue(m)
        self.assertIn("top: parent.top", m.group(0))
        self.assertNotIn("bottom: parent.bottom", m.group(0))
        self.assertIn("height: 1", m.group(0))
        self.assertIn("color: Shell.NovaColors.border", m.group(0))

    def test_AT02_panelhost_corner_bottom_right(self):
        host = (BAR.parent / "shell/PanelHost.qml").read_text(encoding="utf-8")
        self.assertIn("barHeight: NovaScale.px(46)", host)
        self.assertIn(
            'case "corner": return { x: monitorWidth - margin - s.w, y: monitorHeight - barHeight - margin - s.h, w: s.w, h: s.h }', host)
        self.assertIn("_maxH - barHeight", host)

    def test_tray_menu_opens_at_item_top_edge(self):
        text = source("BarContent.qml")
        self.assertIn("mapToItem(null, 0, 0)", text)
        self.assertIn("modelData.display(root.hostWindow, p.x, p.y)", text)

    def test_AT18_background(self):
        text = source("Bar.qml")
        self.assertIn("Qt.alpha(Shell.NovaColors.surface, Shell.NovaScale._tokens.panelOpacity", text)
        m = re.search(r"id: topLine.*?\n    \}", text, re.S)
        self.assertIsNotNone(m)
        self.assertIn("top: parent.top", m.group(0))
        self.assertNotIn("bottom: parent.bottom", m.group(0))
        self.assertIn("height: 1", m.group(0))
        self.assertIn("color: Shell.NovaColors.border", m.group(0))

    def test_every_click_uses_toggle_only(self):
        text = source("BarContent.qml")
        self.assertEqual(len(re.findall(r"navigation\.navigate\(", text)), 1)
        self.assertIn('navigation.navigate("toggle", widget, argument || "")', text)


if __name__ == "__main__":
    unittest.main()
