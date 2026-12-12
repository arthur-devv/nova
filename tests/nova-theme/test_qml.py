"""Q-level tests AT-09 (Python/QML parity) and AT-10 (live reload).

The QML side runs inside Quickshell, headless (QT_QPA_PLATFORM=offscreen), with a
throw-away config directory made of copies of the singletons and the harness
(tst_parity.qml / tst_reload.qml).  Everything lives under a temp HOME.
Skipped when the quickshell binary is not installed.
"""

import json
import logging
import os
import queue
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import novafixtures as fx  # noqa: E402
import novatheme  # noqa: E402

QUICKSHELL = shutil.which("quickshell")
SINGLETON_FILES = ("NovaColors.qml", "NovaScale.qml", "NovaThemeLogic.js")


def strip_ansi(text):
    import re
    return re.sub(r"\x1b\[[0-9;]*m", "", text)


class QuickshellRun:
    """A quickshell process whose console lines are available through a queue."""

    def __init__(self, tmp, harness, extra_env):
        self.config = Path(tmp) / "config"
        self.config.mkdir()
        for name in SINGLETON_FILES:
            shutil.copy(fx.QS_DIR / name, self.config / name)
        shutil.copy(Path(__file__).resolve().parent / harness, self.config / "shell.qml")
        home = Path(tmp) / "home"
        home.mkdir(exist_ok=True)
        env = fx.clean_env(home, **extra_env)
        env["XDG_RUNTIME_DIR"] = str(Path(tmp) / "run")
        (Path(tmp) / "run").mkdir(mode=0o700, exist_ok=True)
        env["XDG_DATA_HOME"] = str(home / ".local" / "share")
        self.lines = queue.Queue()
        self.proc = subprocess.Popen(
            [QUICKSHELL, "--no-duplicate", "-p", str(self.config / "shell.qml")],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, env=env, cwd=str(tmp))
        threading.Thread(target=self._pump, daemon=True).start()

    def _pump(self):
        for line in self.proc.stdout:
            self.lines.put((time.monotonic(), strip_ansi(line.rstrip("\n"))))
        self.lines.put((time.monotonic(), None))

    def wait_line(self, predicate, timeout):
        deadline = time.monotonic() + timeout
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                return None
            try:
                stamp, line = self.lines.get(timeout=remaining)
            except queue.Empty:
                return None
            if line is None:
                return None
            if predicate(line):
                return stamp, line

    def stop(self):
        if self.proc.poll() is None:
            self.proc.terminate()
            try:
                self.proc.wait(5)
            except subprocess.TimeoutExpired:
                self.proc.kill()


@unittest.skipIf(QUICKSHELL is None, "quickshell is not installed")
class AT09Parity(unittest.TestCase):
    NUMBERS = [0, 0.4, 1, 2.5, 8, 10, 13, 15, 22, 44]
    TOKENS = ["control", "card", "panel", "unit", "small", "medium", "large", "detail", "body",
              "section", "title", "navigation", "application", "fast", "exit", "radiusControl",
              "spaceLarge", "typeTitle", "iconSmall", "motionPanel", "controlHeight", "nope"]
    FEATURES = ["network", "power", "calendar", "ethernet", "unknown-feature", "constructor"]

    def setUp(self):
        logging.getLogger("novatheme").setLevel(logging.ERROR)   # unknown-token probes are expected
        self.addCleanup(logging.getLogger("novatheme").setLevel, logging.NOTSET)

    def build_cases(self, tmp):
        cases, specs = [], []
        scale_settings = [
            ({}, "comfortable", 1.0, False),
            ({"scale": 1.5}, "compact", 1.3, False),
            ({"scale": 0.5, "density": "spacious", "textScale": 1.7, "reducedMotion": True},
             "comfortable", 1.0, False),
            ({"scale": 7}, "spacious", 0.2, True),
        ]
        for fixture in ("dark", "light", "lowdark", "lowlight"):
            theme = fx.write_json(Path(tmp) / ("theme-%s.json" % fixture), fx.FIXTURES[fixture]())
            for hc in (False, True):
                n = len(cases)
                iface, density, text_scale, reduced = scale_settings[n % len(scale_settings)]
                iface = dict(iface)
                settings = Path(tmp) / ("settings-%d" % n) / "settings.json"
                fx.write_json(settings, {"interface": iface})
                case = {
                    "id": "%s-%s" % (fixture, "hc" if hc else "normal"),
                    "theme": str(theme), "override": str(Path(tmp) / "no-override.json"),
                    "settings": str(settings), "highContrast": hc,
                    "textScale": text_scale, "density": density, "reducedMotion": reduced,
                    "numbers": self.NUMBERS, "tokens": self.TOKENS, "features": self.FEATURES,
                }
                cases.append(case)
        return cases

    def expected(self, case):
        roles_full = novatheme.resolve_full(theme=case["theme"], palette=case["override"],
                                            settings=case["settings"],
                                            high_contrast=case["highContrast"])
        roles = roles_full["roles"]
        model = novatheme.scale(settings=case["settings"], text_scale=case["textScale"],
                                density=case["density"], reduced_motion=case["reducedMotion"],
                                theme=case["theme"])
        out = {
            "roles": roles, "properties": {**{k: v for k, v in roles.items() if k != "onAccent"}, "textOnAccent": roles["onAccent"]}, "adjusted": roles_full["adjusted"],
            "features": {f: novatheme.feature(f, theme=case["theme"], palette=case["override"],
                                              settings=case["settings"],
                                              high_contrast=case["highContrast"])
                         for f in case["features"]},
            "scale": {"factor": model["factor"],
                      "px": [model["px"](n) for n in case["numbers"]],
                      "font": [model["font"](n) for n in case["numbers"]]},
            "helpers": {"ratio": novatheme.contrast_ratio("#777777", "#ffffff"),
                        "mix": novatheme.mix("#ff0000", "#0000ff", 0.25),
                        "alpha": novatheme.alpha("#123456", 0.5)},
        }
        for kind in ("radius", "space", "icon", "type", "motion"):
            out["scale"][kind] = [model[kind](t) for t in case["tokens"]]
        return out

    def test_python_and_qml_agree(self):
        with tempfile.TemporaryDirectory() as tmp:
            cases = self.build_cases(tmp)
            cases_file = fx.write_json(Path(tmp) / "cases.json", cases)
            run = QuickshellRun(tmp, "tst_parity.qml", {"NOVA_TEST_CASES": str(cases_file)})
            try:
                dumps = {}
                while True:
                    hit = run.wait_line(lambda l: "DUMP " in l or l.endswith("DONE"), 60)
                    self.assertIsNotNone(hit, "harness timed out; got %s" % sorted(dumps))
                    line = hit[1]
                    if line.endswith("DONE"):
                        break
                    payload = line[line.index("DUMP ") + 5:]
                    case_id, _, body = payload.partition(" ")
                    dumps[case_id] = json.loads(body)
            finally:
                run.stop()
            self.assertEqual(len(dumps), 8)
            for case in cases:
                with self.subTest(case["id"]):
                    got, want = dumps[case["id"]], self.expected(case)
                    for section in ("roles", "properties", "adjusted", "features", "helpers"):
                        self.assertEqual(got[section], want[section], section)
                    self.assertEqual(got["scale"], want["scale"])
                    if case["id"].startswith("low"):
                        self.assertTrue(want["adjusted"], "fixture should exercise adjustment")


@unittest.skipIf(QUICKSHELL is None, "quickshell is not installed")
class AT10LiveReload(unittest.TestCase):
    LIMIT = 1.0

    def expect_events(self, run, expected, started):
        """Wait until every (name, value) pair has been reported, in any order.
        Returns the time of the last one after `started`; each must be < LIMIT."""
        pending = {"%s %s" % pair for pair in expected}
        latest = 0.0
        while pending:
            hit = run.wait_line(lambda l: " EVENT " in l, 5)
            self.assertIsNotNone(hit, "missing events: %s" % sorted(pending))
            stamp, line = hit
            key = line[line.index(" EVENT ") + 7:]
            if key in pending:
                pending.discard(key)
                latest = max(latest, stamp - started)
        self.assertLess(latest, self.LIMIT, "%s took %.2fs" % (expected, latest))
        return latest

    def expect_event(self, run, name, value, started):
        return self.expect_events(run, [(name, value)], started)

    def write(self, path, data, atomic=True):
        text = data if isinstance(data, str) else json.dumps(data)
        path = Path(path)
        path.parent.mkdir(parents=True, exist_ok=True)
        if atomic:                     # how most writers (and the palette pipeline) replace files
            tmp = path.with_name(path.name + ".tmp")
            tmp.write_text(text)
            os.replace(tmp, path)
        else:
            path.write_text(text)
        return time.monotonic()

    def test_changes_arrive_within_one_second(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp) / "home"
            theme = fx.write_json(Path(tmp) / "theme.json", fx.dark())
            settings = home / ".config" / "nova" / "settings.json"
            override = home / ".cache" / "nova" / "theme" / "palette.json"
            fx.write_json(settings, {"interface": {"scale": 1.0}})
            run = QuickshellRun(tmp, "tst_reload.qml", {"NOVA_TEST_THEME": str(theme)})
            try:
                self.assertIsNotNone(run.wait_line(lambda l: l.endswith("READY"), 30), "no READY")
                timings = {}

                # 1. override palette appears (file did not exist at start)
                new = fx.palette_of(fx.dark())
                new.update({"base": "#101820", "text": "#ffffff"})
                t0 = self.write(override, new)
                timings["override created"] = self.expect_event(run, "background", "#101820", t0)

                # 2. override palette rewritten in place and by atomic replace
                new["base"] = "#201810"
                t0 = self.write(override, new, atomic=False)
                timings["override rewritten (in place)"] = self.expect_event(run, "background", "#201810", t0)
                new["base"] = "#182010"
                t0 = self.write(override, new, atomic=True)
                timings["override rewritten (replace)"] = self.expect_event(run, "background", "#182010", t0)

                # 3. an invalid override is ignored as a whole: back to the theme file
                t0 = self.write(override, "{broken")
                timings["override invalid"] = self.expect_event(run, "background", fx.dark()["base"], t0)

                # 4. theme file changes (accent) while no override is active
                changed = fx.dark()
                changed["blue"] = "#112233"
                t0 = self.write(theme, changed)
                timings["theme rewritten"] = self.expect_event(run, "accent", "#112233", t0)

                # 5. settings: scale changes
                t0 = self.write(settings, {"interface": {"scale": 2.0}})
                timings["settings scale"] = self.expect_events(
                    run, [("factor", "2"), ("px", "20"), ("font", "20"), ("radius", "20")], t0)

                # 6. settings: high contrast and reduced motion
                t0 = self.write(settings, {"interface": {"scale": 2.0, "highContrast": True,
                                                         "reducedMotion": True}})
                timings["settings highContrast"] = self.expect_events(
                    run, [("highContrastActive", "true"), ("motion", "0")], t0)

                # 7. settings file removed: back to factor 1.0
                settings.unlink()
                t0 = time.monotonic()
                timings["settings removed"] = self.expect_events(
                    run, [("factor", "1"), ("px", "10"), ("motion", "140")], t0)
            finally:
                run.stop()
            for label, seconds in timings.items():
                print("AT-10 %-30s %.3f s" % (label, seconds), file=sys.stderr)


@unittest.skipIf(QUICKSHELL is None, "quickshell is not installed")
class AT12SwatchesSmoke(unittest.TestCase):
    """The manual test AT-12 needs a human; this only checks that Swatches.qml loads."""

    def test_swatches_load(self):
        with tempfile.TemporaryDirectory() as tmp:
            run = QuickshellRun(tmp, "Swatches.qml", {})
            try:
                hit = run.wait_line(lambda l: "SWATCHES" in l or "ERROR" in l, 30)
            finally:
                run.stop()
            self.assertIsNotNone(hit)
            self.assertTrue(hit[1].endswith("SWATCHES 16"), hit[1])


if __name__ == "__main__":
    unittest.main()
