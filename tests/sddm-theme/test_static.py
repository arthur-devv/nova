"""AT-09, AT-10, AT-16 (U level)."""
import configparser, json, os, re, subprocess, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
THEME = os.path.join(REPO, "system", "sddm", "nova")
INSTALLER = os.path.join(REPO, "system", "sddm", "install-sddm-theme.sh")
PALETTE_CANDIDATES = [
    "/mission/inbox/aurora-theme.json",
    os.path.join(REPO, "home/.config/hypr/scripts/quickshell/aurora-theme.json"),
]


def palette():
    for p in PALETTE_CANDIDATES:
        if os.path.isfile(p):
            with open(p, encoding="utf-8") as f:
                return json.load(f)
    raise unittest.SkipTest("aurora-theme.json not found")


def lum(h):
    c = [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    c = [x / 12.92 if x <= 0.03928 else ((x + 0.055) / 1.055) ** 2.4 for x in c]
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]


def ratio(a, b):
    la, lb = sorted((lum(a), lum(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


COLOR_MAP = {"colorBackdrop": "mantle", "colorBase": "base", "colorSurface": "surface0",
             "colorText": "text", "colorMuted": "subtext0", "colorAccent": "blue",
             "colorError": "red"}


def theme_conf():
    cp = configparser.ConfigParser(interpolation=None)
    with open(os.path.join(THEME, "theme.conf"), encoding="utf-8") as f:
        cp.read_file(f)
    return cp["General"]


class Metadata(unittest.TestCase):
    def test_AT09_metadata_and_conf(self):
        cp = configparser.ConfigParser(interpolation=None)
        cp.optionxform = str
        with open(os.path.join(THEME, "metadata.desktop"), encoding="utf-8") as f:
            cp.read_file(f)
        m = cp["SddmGreeterTheme"]
        with open(os.path.join(REPO, "home/.config/hypr/VERSION"), encoding="utf-8") as f:
            version = f.read().strip()
        expect = {"Name": "Nova", "Type": "sddm-theme", "Version": version, "Website": "",
                  "MainScript": "Main.qml", "ConfigFile": "theme.conf", "QtVersion": "6",
                  "Theme-Id": "nova", "Theme-API": "2.0", "License": "MIT"}
        for k, v in expect.items():
            self.assertEqual(m[k], v, k)
        self.assertTrue(m["Description"].strip())
        g = theme_conf()
        for k, v in {"background": "charcoal.png", "clock24": "true", "allowManualUser": "false",
                     "animations": "true", "typeface": "Noto Sans"}.items():
            self.assertEqual(g[k], v, k)
        with open(os.path.join(THEME, g["background"]), "rb") as image, open(
                os.path.join(REPO, "assets/wallpapers/nova-charcoal-plain-3840x2160.png"), "rb") as original:
            self.assertEqual(image.read(), original.read())
        pal = palette()
        for k, src in COLOR_MAP.items():
            self.assertRegex(g[k], r"^#[0-9a-fA-F]{6}$", k)
            self.assertEqual(g[k].lower(), pal[src].lower(), k)
        with open(os.path.join(THEME, "theme.conf"), encoding="utf-8") as f:
            text = f.read()
        for k, src in COLOR_MAP.items():
            self.assertIn("# %s <- %s" % (k, src), text)

    def test_AT10_contrast(self):
        g = theme_conf()
        for fg, bg in (("colorText", "colorBase"), ("colorText", "colorSurface"),
                       ("colorMuted", "colorBase"), ("colorError", "colorSurface"),
                       ("colorMuted", "colorSurface"), ("colorBase", "colorAccent")):
            self.assertGreaterEqual(ratio(g[fg], g[bg]), 4.5, "%s on %s" % (fg, bg))


class Static(unittest.TestCase):
    def files(self):
        out = []
        for root in (os.path.join(REPO, "system", "sddm"), HERE):
            for d, _, names in os.walk(root):
                if "__pycache__" in d:
                    continue
                out += [os.path.join(d, n) for n in names]
        return out

    def test_AT16_static(self):
        qml = [f for f in self.files() if f.endswith(".qml") and f.startswith(THEME)]
        self.assertTrue(qml)
        for f in qml:
            with open(f, encoding="utf-8") as fh:
                t = fh.read()
            for m in re.finditer(r"^\s*import\s+(\S+)(.*)$", t, re.M):
                mod = m.group(1)
                self.assertTrue(mod in ("QtQuick", "QtQuick.Controls", "QtQuick.Effects")
                                or mod.startswith('"'), "%s imports %s" % (f, mod))
            for bad in ("Process", "XMLHttpRequest", "Qt.openUrlExternally"):
                self.assertNotIn(bad, t, f)
        subprocess.run(["bash", "-n", INSTALLER], check=True)
        me = os.path.abspath(__file__)
        user = os.environ.get("USER") or ""
        for f in self.files():
            if os.path.abspath(f) == me or f.endswith(".pyc") or f.endswith("test_installer.py"):
                continue
            with open(f, encoding="utf-8", errors="replace") as fh:
                t = fh.read()
            self.assertNotIn("/home/", t, f)
            self.assertNotIn("$USER", t, f)
            if len(user) > 3 and user.lower() != "nova":  # product name is not a personal name
                self.assertNotIn(user, t, f)


if __name__ == "__main__":
    unittest.main()
