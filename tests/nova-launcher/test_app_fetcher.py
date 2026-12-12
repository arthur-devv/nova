"""CR-017 indexer tests: AT-01..AT-06, AT-15, AT-18."""
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
SHELL = HERE.parents[1] / "home/.config/hypr/scripts/quickshell/applauncher"
FETCHER = SHELL / "app_fetcher.py"


def entry(name="App", exec_="app", extra="", typ="Application"):
    return f"[Desktop Entry]\nType={typ}\nName={name}\nExec={exec_}\n{extra}\n"


class Sandbox:
    def __init__(self, test):
        self.tmp = tempfile.TemporaryDirectory()
        test.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.home = self.root / "home"
        self.user = self.root / "user"
        self.sys1 = self.root / "sys1"
        self.bin = self.root / "bin"
        for d in (self.home, self.user, self.sys1, self.bin):
            d.mkdir()
        self.env = {"PATH": f"{self.bin}:/usr/bin:/bin", "HOME": str(self.home),
                    "XDG_DATA_HOME": str(self.user), "XDG_DATA_DIRS": str(self.sys1),
                    "XDG_CURRENT_DESKTOP": "Hyprland", "LANG": "C"}

    def write(self, base, rel, text):
        path = Path(base) / "applications" / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        return path

    def run(self, **env):
        e = dict(self.env, **env)
        r = subprocess.run([sys.executable, "-I", str(FETCHER)], env=e, capture_output=True, timeout=30)
        items = json.loads(r.stdout) if r.stdout.strip() else None
        # The indexer always reads the system Flatpak folder; ignore entries the
        # host provides there so the tests see only their own fixtures.
        if isinstance(items, list):
            items = [i for i in items if str(i.get("path", "")).startswith(str(self.root))]
        return r.returncode, items


class IndexerTests(unittest.TestCase):
    def sb(self):
        return Sandbox(self)

    def test_at01_sources_and_ids(self):
        s = self.sb()
        s.write(s.user, "dup.desktop", entry("User Dup"))
        s.write(s.sys1, "dup.desktop", entry("System Dup"))
        s.write(s.sys1, "kde/foo.desktop", entry("Foo"))
        fp = s.home / ".local/share/flatpak/exports/share"
        s.write(fp, "org.x.Y.desktop", entry("Flat"))
        # flatpak dir also listed in XDG_DATA_DIRS: indexed once
        code, items = s.run(XDG_DATA_DIRS=f"{s.sys1}:{fp}")
        self.assertEqual(code, 0)
        ids = [i["appId"] for i in items]
        self.assertEqual(sorted(ids), ["dup.desktop", "kde-foo.desktop", "org.x.Y.desktop"])
        self.assertEqual(next(i for i in items if i["appId"] == "dup.desktop")["name"], "User Dup")
        self.assertTrue(next(i for i in items if i["appId"] == "dup.desktop")["path"].startswith(str(s.user)))

    def test_at01_defaults_without_env(self):
        s = self.sb()
        s.write(s.home / ".local/share", "a.desktop", entry("Default Home"))
        env = {k: v for k, v in s.env.items() if k not in ("XDG_DATA_HOME", "XDG_DATA_DIRS")}
        r = subprocess.run([sys.executable, "-I", str(FETCHER)], env=env, capture_output=True)
        self.assertIn("Default Home", [i["name"] for i in json.loads(r.stdout)])

    def test_at02_filtering(self):
        s = self.sb()
        w = lambda n, t: s.write(s.sys1, n, t)
        w("keep.desktop", entry("Keep"))
        w("keep2.desktop", entry("Keep2", extra="OnlyShowIn=GNOME;Hyprland;\nNotShowIn=KDE;"))
        w("keep3.desktop", entry("Keep3", extra="TryExec=sh"))
        w("nodisplay.desktop", entry("a", extra="NoDisplay=true"))
        w("hidden.desktop", entry("b", extra="Hidden=true"))
        w("link.desktop", entry("c", typ="Link"))
        w("only.desktop", entry("d", extra="OnlyShowIn=GNOME;"))
        w("notshow.desktop", entry("e", extra="NotShowIn=Hyprland;"))
        w("tryexec.desktop", entry("f", extra="TryExec=definitely-not-here"))
        w("bad.desktop", "this is not\x00 a desktop file\n[broken\n")
        w("bad2.desktop", "Name=x\n")
        code, items = s.run()
        self.assertEqual(code, 0)
        self.assertEqual(sorted(i["appId"] for i in items),
                         ["keep.desktop", "keep2.desktop", "keep3.desktop"])

    def test_at02_current_desktop_list_case_sensitive(self):
        s = self.sb()
        s.write(s.sys1, "o.desktop", entry("O", extra="OnlyShowIn=Sway;"))
        self.assertEqual(s.run(XDG_CURRENT_DESKTOP="Hyprland:Sway")[1][0]["appId"], "o.desktop")
        self.assertEqual(s.run(XDG_CURRENT_DESKTOP="sway")[1], [])

    def test_at03_locale(self):
        s = self.sb()
        s.write(s.sys1, "l.desktop", entry("Plain", extra="Name[de]=Deutsch\nName[de_DE]=Deutschland\nComment=C\nComment[de]=Kommentar"))
        s.write(s.sys1, "m.desktop", entry("Plain2", extra="Name[de]=NurDe"))
        s.write(s.sys1, "n.desktop", entry("Plain3", extra="Name[fr]=Francais"))
        names = lambda **e: {i["appId"]: i for i in s.run(**e)[1]}
        r = names(LANG="de_DE.UTF-8")
        self.assertEqual(r["l.desktop"]["name"], "Deutschland")
        self.assertEqual(r["l.desktop"]["comment"], "Kommentar")
        self.assertEqual(r["m.desktop"]["name"], "NurDe")
        self.assertEqual(r["n.desktop"]["name"], "Plain3")
        self.assertEqual(names(LANG="de_AT")["l.desktop"]["name"], "Deutsch")
        self.assertEqual(names(LANG="de_DE.UTF-8", LC_MESSAGES="C")["l.desktop"]["name"], "Plain")
        self.assertEqual(names()["l.desktop"]["name"], "Plain")

    def test_at04_exec_codes(self):
        s = self.sb()
        cases = {
            "a": ("foo %U", "foo"),
            "b": ("foo %f %F %u %d %D %n %N %v %m", "foo"),
            "c": ("foo %i", "foo --icon ico"),
            "d": ("foo %c", "foo The Name"),
            "e": ("foo %k", None),
            "f": ("foo 100%% %U", "foo 100%"),
            "g": ('foo --bar "a b" %U', 'foo --bar "a b"'),
        }
        for k, (ex, _) in cases.items():
            s.write(s.sys1, f"{k}.desktop", entry("The Name", ex, "Icon=ico"))
        items = {i["appId"]: i for i in s.run()[1]}
        for k, (_, want) in cases.items():
            got = items[f"{k}.desktop"]["exec"]
            if want is None:
                want = f"foo {items[k + '.desktop']['path']}"
            self.assertEqual(got, want, k)
        s.write(s.sys1, "h.desktop", entry("NoIcon", "foo %i"))
        h = next(i for i in s.run()[1] if i["appId"] == "h.desktop")
        self.assertEqual((h["exec"], h["icon"]), ("foo", ""))

    def test_at05_output_shape_sorted_and_unreadable(self):
        s = self.sb()
        s.write(s.sys1, "z.desktop", entry("beta", extra="Keywords=x;y\\;z;\nCategories=Utility;Network;\nTerminal=true\nGenericName=G\nComment=Cm"))
        s.write(s.sys1, "y.desktop", entry("Alpha"))
        s.write(s.sys1, "x.desktop", entry("alpha"))
        s.write(s.sys1, "w.desktop", entry("Gamma"))
        p = s.write(s.sys1, "locked.desktop", entry("Locked"))
        p.chmod(0)
        s.write(s.sys1, "bin.desktop", "")
        (p.parent / "bin.desktop").write_bytes(b"\xff\xfe\x00bad")
        code, items = s.run()
        self.assertEqual(code, 0)
        self.assertEqual([i["name"] for i in items][:3], ["alpha", "Alpha", "beta"])
        keys = {"name": str, "appId": str, "exec": str, "icon": str, "comment": str,
                "genericName": str, "keywords": list, "categories": list, "terminal": bool, "path": str}
        for i in items:
            self.assertEqual(set(i), set(keys))
            for k, t in keys.items():
                self.assertIsInstance(i[k], t)
        b = next(i for i in items if i["name"] == "beta")
        self.assertEqual((b["keywords"], b["categories"], b["terminal"]), (["x", "y;z"], ["Utility", "Network"], True))

    def test_at05_sort_ties_by_appid(self):
        s = self.sb()
        s.write(s.sys1, "b.desktop", entry("Same"))
        s.write(s.sys1, "a.desktop", entry("same"))
        ids = [i["appId"] for i in s.run()[1]]
        self.assertEqual(ids, ["a.desktop", "b.desktop"])

    @unittest.skipIf(os.environ.get("NOVA_SKIP_TIMING") == "1", "timing skipped")
    def test_at06_speed(self):
        s = self.sb()
        for n in range(500):
            s.write(s.sys1, f"app{n:03}.desktop", entry(f"App {n}", f"app{n} %U", "Icon=x\nComment=c\nCategories=A;B;\nTryExec=sh\nName[de]=D"))
        best = 9
        for _ in range(3):
            t = time.perf_counter()
            code, items = s.run(LANG="de_DE.UTF-8")
            best = min(best, time.perf_counter() - t)
        self.assertEqual(len(items), 500)
        self.assertLess(best, 0.3)

    def test_at18_exit_codes(self):
        s = self.sb()
        s.write(s.sys1, "a.desktop", entry("A" * 100))
        for n in range(3000):
            s.write(s.sys1, f"b{n}.desktop", entry("B" * 100))
        env = dict(s.env)
        r, w = os.pipe()
        os.close(r)  # reader gone -> broken pipe
        p = subprocess.run([sys.executable, "-I", str(FETCHER)], env=env, stdout=w, stderr=subprocess.DEVNULL)
        os.close(w)
        self.assertEqual(p.returncode, 1)
        p = subprocess.run(f'"{sys.executable}" -I "{FETCHER}" >&-', shell=True, env=env, stderr=subprocess.DEVNULL)
        self.assertEqual(p.returncode, 1)
        p = subprocess.run([sys.executable, "-I", str(FETCHER)], env=env, stdout=subprocess.DEVNULL)
        self.assertEqual(p.returncode, 0)


class StaticTests(unittest.TestCase):
    def test_at15_no_shell(self):
        files = [FETCHER, SHELL / "Launcher.qml", SHELL / "LauncherRows.js"]
        bad = re.compile(r"\b(bash|sh)\b[\"',\s]+-c\b|\beval\s*\(|shell\s*=\s*True|os\.system|\bpopen\b", re.I)
        for f in files:
            self.assertTrue(f.exists() or f.name.startswith("Launcher"), f)
            for n, line in enumerate(f.read_text().splitlines(), 1):
                self.assertIsNone(bad.search(line), f"{f.name}:{n}: {line}")

    def test_at15_exec_splitting_is_pure(self):
        src = (SHELL / "LauncherRows.js").read_text()
        self.assertIn("splitExec", src)
        self.assertNotIn("execDetached", src)


if __name__ == "__main__":
    unittest.main()
