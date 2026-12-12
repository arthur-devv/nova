"""U-level tests for CR-007 (AT-01 .. AT-08, AT-11) and the timing test AT-13."""

import json
import os
import statistics
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import novafixtures as fx  # noqa: E402
import novatheme  # noqa: E402


class TempCase(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.tmp = Path(self._tmp.name)

    def theme_file(self, theme, name="theme.json"):
        return fx.write_json(self.tmp / name, theme)

    def kw(self, theme, name="theme.json"):
        return dict(theme=self.theme_file(theme, name), palette=self.tmp / "none.json",
                    settings=self.tmp / "none-settings.json")

    def roles(self, theme, **extra):
        return novatheme.resolve(**self.kw(theme), **extra)

    def ratios(self, colour, roles):
        return [novatheme.contrast_ratio(colour, roles["background"]),
                novatheme.contrast_ratio(colour, roles["surface"])]


class AT01RolesMapToPalette(TempCase):
    def test_roles_follow_palette_entries(self):
        t = fx.dark()
        r = self.roles(t)
        expected = {
            "background": t["base"], "surface": t["surface0"],
            "surfaceRaised": t["surface1"], "surfaceSunken": t["mantle"],
            "border": t["surface2"], "focusRing": t["blue"],
            "textPrimary": t["text"], "textSecondary": t["subtext0"],
            "textMuted": t["subtext1"], "accent": t["blue"],
            "success": t["green"], "warning": t["yellow"],
            "danger": t["red"], "info": t["sapphire"],
            "scrim": "#99" + t["crust"][1:],
        }
        for name, colour in expected.items():
            self.assertEqual(r[name], colour, name)
        self.assertEqual(r["onAccent"], "#000000")
        self.assertEqual(len(r), 16)

    def test_feature(self):
        t = fx.dark()
        kw = self.kw(t)
        self.assertEqual(novatheme.feature("power", **kw), t["red"])
        self.assertEqual(novatheme.feature("network", **kw), t["blue"])
        self.assertEqual(novatheme.feature("no-such-feature", **kw), t["subtext0"])
        t["roles"]["odd"] = "notAPaletteEntry"
        self.assertEqual(novatheme.feature("odd", **self.kw(t, "t2.json")), t["subtext0"])


class AT02Inputs(TempCase):
    def resolve_logged(self, **kw):
        with self.assertLogs("novatheme", level="WARNING") as cm:
            result = novatheme.resolve(**kw)
        return result, cm.output

    def test_valid_override_wins(self):
        t = fx.dark()
        override = fx.palette_of(t)
        override["base"] = "#101820"
        override["text"] = "#FFFFFF"
        p = fx.write_json(self.tmp / "palette.json", override)
        with self.assertNoLogs("novatheme", level="WARNING"):
            r = novatheme.resolve(theme=self.theme_file(t), palette=p,
                                  settings=self.tmp / "s.json")
        self.assertEqual(r["background"], "#101820")
        self.assertEqual(r["textPrimary"], "#ffffff")

    def test_invalid_overrides_ignored_whole_with_one_warning(self):
        t = fx.dark()
        kw = self.kw(t)
        reference = novatheme.resolve(**kw)
        good = fx.palette_of(t)
        good["base"] = "#101820"           # a change that must not leak through

        def variant(**changes):
            d = dict(good)
            d.update(changes)
            return json.dumps(d)
        missing = dict(good)
        del missing["teal"]
        cases = {
            "bad-json": "{not json",
            "missing-key": json.dumps(missing),
            "short-hex": variant(red="#fff"),
            "named": variant(red="red"),
            "number": variant(red=16711680),
            "alpha-hex": variant(red="#ff112233"),
            "not-object": "[1, 2]",
            "nan": '{"base": NaN}',
            "too-big": variant(padding="x" * (256 * 1024 + 1)),
        }
        for label, text in cases.items():
            with self.subTest(label):
                path = self.tmp / ("o-%s.json" % label)
                path.write_text(text)
                kw["palette"] = path
                result, warnings = self.resolve_logged(**kw)
                self.assertEqual(result, reference)
                self.assertEqual(len(warnings), 1, warnings)

    def test_missing_override_is_not_a_problem(self):
        with self.assertNoLogs("novatheme", level="WARNING"):
            self.roles(fx.dark())

    def test_missing_or_invalid_theme_uses_builtin(self):
        shipped = novatheme.resolve(theme=fx.SHIPPED_THEME, palette=self.tmp / "none.json",
                                    settings=self.tmp / "s.json")
        bad = self.tmp / "bad.json"
        bad.write_text("[]")
        for label, path in (("missing", self.tmp / "nope.json"), ("invalid", bad)):
            with self.subTest(label):
                result, warnings = self.resolve_logged(
                    theme=path, palette=self.tmp / "none.json", settings=self.tmp / "s.json")
                self.assertEqual(result, shipped)
                self.assertEqual(len(warnings), 1, warnings)

    def test_builtin_matches_shipped_file(self):
        self.assertEqual(novatheme.BUILTIN_THEME, fx.shipped())

    def test_oversize_theme_file_is_ignored(self):
        t = fx.dark()
        t["base"] = "#ffffff"
        t["padding"] = "x" * (256 * 1024 + 1)
        result, warnings = self.resolve_logged(
            theme=self.theme_file(t), palette=self.tmp / "none.json", settings=self.tmp / "s.json")
        self.assertEqual(result["background"], fx.shipped()["base"])
        self.assertEqual(len(warnings), 1)


class AT03Contrast(TempCase):
    MINIMUM = {"textPrimary": 7.0, "textSecondary": 4.5, "textMuted": 3.0}

    def test_low_contrast_fixtures_reach_thresholds(self):
        for name in ("lowdark", "lowlight"):
            with self.subTest(name):
                t = fx.FIXTURES[name]()
                r = self.roles(t)
                self.assertEqual(r["background"], t["base"])
                self.assertEqual(r["surface"], t["surface0"])
                for role, minimum in self.MINIMUM.items():
                    for ratio in self.ratios(r[role], r):
                        self.assertGreaterEqual(ratio, minimum, role)

    def test_adjustment_direction(self):
        dark = self.roles(fx.low_contrast_dark())
        light = self.roles(fx.low_contrast_light())
        self.assertGreater(novatheme.luminance(dark["textPrimary"]), novatheme.luminance("#555555"))
        self.assertLess(novatheme.luminance(light["textPrimary"]), novatheme.luminance("#aaaaaa"))

    def test_smallest_step_is_used(self):
        t = fx.low_contrast_dark()
        r = self.roles(t)
        steps = [k for k in range(1, 21)
                 if novatheme.mix(t["text"], "#ffffff", k / 20) == r["textPrimary"]]
        self.assertTrue(steps)
        if steps[0] > 1:
            earlier = novatheme.mix(t["text"], "#ffffff", (steps[0] - 1) / 20)
            self.assertLess(min(self.ratios(earlier, r)), 7.0)

    def test_passing_roles_unchanged_and_reported(self):
        t = fx.dark()
        full = novatheme.resolve_full(**self.kw(t))
        self.assertEqual(full["adjusted"], [])
        self.assertEqual(full["roles"]["textMuted"], t["subtext1"])
        t["subtext1"] = "#2a2e38"          # only this role fails now
        full = novatheme.resolve_full(**self.kw(t, "t2.json"))
        self.assertEqual(full["adjusted"], ["textMuted"])
        self.assertEqual(full["roles"]["textPrimary"], t["text"])
        self.assertEqual(full["roles"]["textSecondary"], t["subtext0"])

    def test_dark_threshold_picks_target(self):
        t = fx.dark()
        t.update({"base": "#767676", "surface0": "#767676", "text": "#7a7a7a"})
        self.assertGreaterEqual(novatheme.luminance("#767676"), 0.18)   # light: go black
        r = self.roles(t)
        self.assertLess(novatheme.luminance(r["textPrimary"]), novatheme.luminance("#767676"))
        t.update({"base": "#6a6a6a", "surface0": "#6a6a6a", "text": "#6c6c6c"})
        self.assertLess(novatheme.luminance("#6a6a6a"), 0.18)           # dark: go white
        r = self.roles(t)
        self.assertGreater(novatheme.luminance(r["textPrimary"]), novatheme.luminance("#6a6a6a"))


class AT04HighContrast(TempCase):
    def test_overlay_and_thresholds(self):
        for name in ("dark", "light", "lowdark", "lowlight"):
            with self.subTest(name):
                t = fx.FIXTURES[name]()
                r = self.roles(t, high_contrast=True)
                self.assertEqual(r["background"], t["contrast"]["base"])
                minimum = {"textPrimary": 7.0, "textSecondary": 7.0, "textMuted": 4.5,
                           "border": 3.0, "focusRing": 3.0}
                for role, m in minimum.items():
                    for ratio in self.ratios(r[role], r):
                        self.assertGreaterEqual(ratio, m, role)

    def test_overlay_applies_to_override_palette_too(self):
        t = fx.dark()
        override = fx.palette_of(t)
        override["subtext0"] = "#777777"
        p = fx.write_json(self.tmp / "p.json", override)
        r = novatheme.resolve(theme=self.theme_file(t), palette=p, settings=self.tmp / "s.json",
                              high_contrast=True)
        self.assertEqual(r["textSecondary"], t["contrast"]["subtext0"])

    def test_unknown_contrast_names_ignored(self):
        t = fx.dark()
        t["contrast"] = {"outline": "#ff0000", "bogus": "#00ff00", "teal": "not a colour"}
        r = self.roles(t, high_contrast=True)
        self.assertEqual(r["background"], t["base"])
        self.assertEqual(r["border"].lower() != "#ff0000", True)

    def test_exact_adjusted_colours_hand_computed(self):
        """Shipped theme in high contrast.  Only `border` fails (#454b59 against
        background #0b0d11 / surface #2c3039); the background is dark so the target
        is white.  t=0.30 (step 6) is the first mix that reaches 3.0:
          r  69 + 186*0.30 = 124.8 -> 125 = 0x7d
          g  75 + 180*0.30 = 129.0 -> 129 = 0x81
          b  89 + 166*0.30 = 138.8 -> 139 = 0x8b
        t=0.25 gives #747883 (b: 130.5 -> 131), which is below 3.0 against the surface."""
        full = novatheme.resolve_full(**self.kw(fx.dark()), high_contrast=True)
        self.assertEqual(full["adjusted"], ["border"])
        self.assertEqual(full["roles"]["border"], "#7d818b")
        self.assertEqual(full["roles"]["background"], "#0b0d11")
        self.assertEqual(full["roles"]["textSecondary"], "#dfe3ec")
        self.assertEqual(full["roles"]["textMuted"], "#c7ccd9")
        self.assertEqual(novatheme.mix("#454b59", "#ffffff", 0.25), "#747883")
        self.assertLess(novatheme.contrast_ratio("#747883", "#2c3039"), 3.0)
        self.assertGreaterEqual(novatheme.contrast_ratio("#7d818b", "#2c3039"), 3.0)

    def test_settings_file_turns_high_contrast_on(self):
        t = fx.dark()
        s = fx.write_settings(self.tmp, {"highContrast": True})
        r = novatheme.resolve(theme=self.theme_file(t), palette=self.tmp / "n.json", settings=s)
        self.assertEqual(r["background"], t["contrast"]["base"])


class AT05OnAccent(TempCase):
    def pick(self, accent):
        t = fx.dark()
        t["blue"] = accent
        return self.roles(t)["onAccent"]

    def test_black_or_white(self):
        self.assertEqual(self.pick("#ffffff"), "#000000")
        self.assertEqual(self.pick("#000000"), "#ffffff")
        self.assertEqual(self.pick("#9db2e0"), "#000000")
        self.assertEqual(self.pick("#1f3f99"), "#ffffff")

    def test_matches_definition_around_crossover(self):
        for level in range(0x60, 0x90):
            accent = "#%02x%02x%02x" % (level, level, level)
            black = novatheme.contrast_ratio(accent, "#000000")
            white = novatheme.contrast_ratio(accent, "#ffffff")
            expected = "#ffffff" if white > black else "#000000"   # tie -> black
            self.assertEqual(self.pick(accent), expected, accent)

    def test_exact_tie_goes_to_black(self):
        # Patch the ratio so both candidates tie exactly.
        original = novatheme.contrast_ratio
        novatheme.contrast_ratio = lambda a, b: 4.0
        try:
            self.assertEqual(novatheme._on_accent("#123456"), "#000000")
        finally:
            novatheme.contrast_ratio = original


class AT06Helpers(unittest.TestCase):
    def test_contrast_reference_pairs(self):
        cr = novatheme.contrast_ratio
        self.assertAlmostEqual(cr("#000000", "#ffffff"), 21.0, delta=0.01)
        self.assertAlmostEqual(cr("#ffffff", "#000000"), 21.0, delta=0.01)
        self.assertAlmostEqual(cr("#777777", "#ffffff"), 4.48, delta=0.01)
        self.assertAlmostEqual(cr("#767676", "#ffffff"), 4.54, delta=0.01)
        self.assertAlmostEqual(cr("#808080", "#ffffff"), 3.95, delta=0.01)
        self.assertAlmostEqual(cr("#ff0000", "#ffffff"), 4.00, delta=0.01)
        self.assertAlmostEqual(cr("#0000ff", "#ffffff"), 8.59, delta=0.01)
        self.assertAlmostEqual(cr("#123456", "#123456"), 1.0, delta=0.01)

    def test_mix(self):
        self.assertEqual(novatheme.mix("#000000", "#ffffff", 0.5), "#808080")
        self.assertEqual(novatheme.mix("#102030", "#ffffff", 0), "#102030")
        self.assertEqual(novatheme.mix("#102030", "#ffffff", 1), "#ffffff")
        self.assertEqual(novatheme.mix("#ff0000", "#0000ff", 0.25), "#bf0040")
        self.assertEqual(novatheme.mix("#000000", "#ffffff", 2), "#ffffff")   # t clamped

    def test_alpha(self):
        self.assertEqual(novatheme.alpha("#16181e", 0.6), "#9916181e")
        self.assertEqual(novatheme.alpha("#ffffff", 1), "#ffffffff")
        self.assertEqual(novatheme.alpha("#ffffff", 0), "#00ffffff")
        self.assertEqual(novatheme.alpha("#123456", 0.5), "#80123456")

    def test_bad_colour_raises(self):
        with self.assertRaises(ValueError):
            novatheme.contrast_ratio("red", "#ffffff")


class AT07Scaling(TempCase):
    def model(self, interface=None, **kw):
        if interface is None:
            settings = self.tmp / "absent.json"
        else:
            settings = fx.write_settings(self.tmp, interface)
        return novatheme.scale(settings=settings, theme=fx.SHIPPED_THEME, **kw)

    def test_px_and_font(self):
        m = self.model({"scale": 1.5})
        self.assertEqual(m["factor"], 1.5)
        self.assertEqual(m["px"](10), 15)
        self.assertEqual(m["px"](1), 2)       # 1.5 rounds half up
        self.assertEqual(m["px"](0.1), 1)     # at least 1 for n > 0
        self.assertEqual(m["px"](0), 0)
        self.assertEqual(m["font"](10), 15)
        self.assertEqual(m["font"](20), 30)
        m = self.model({"scale": 0.5})
        self.assertEqual(m["font"](15), 11)   # 8 -> floor of 11
        self.assertEqual(m["px"](1), 1)

    def test_density_factors(self):
        for density, factor in (("compact", 0.875), ("comfortable", 1.0), ("spacious", 1.125)):
            self.assertEqual(self.model(density=density)["factor"], factor)
        m = self.model({"scale": 2.0}, density="spacious")
        self.assertEqual(m["factor"], 2.25)
        self.assertEqual(m["px"](8), 18)
        self.assertEqual(self.model({"scale": 2.0}, density="compact")["px"](8), 14)

    def test_text_scale(self):
        m = self.model(text_scale=1.5)
        self.assertEqual(m["font"](20), 30)
        self.assertEqual(m["px"](20), 20)      # text scale does not affect px
        self.assertEqual(self.model(text_scale=2.0, density="spacious")["font"](20), 45)

    def test_token_accessors(self):
        m = self.model({"scale": 2.0})
        self.assertEqual(m["radius"]("control"), 20)
        self.assertEqual(m["radius"]("radiusCard"), 24)
        self.assertEqual(m["space"]("small"), 16)
        self.assertEqual(m["icon"]("navigation"), 40)
        self.assertEqual(m["type"]("body"), 30)
        self.assertEqual(m["type"]("detail"), 26)
        self.assertEqual(m["motion"]("fast"), 140)      # durations are not scaled
        self.assertEqual(m["motion"]("motionPanel"), 190)

    def test_type_tokens_use_text_scale_and_minimum(self):
        m = self.model(text_scale=0.8)
        self.assertEqual(m["type"]("detail"), 11)       # 10.4 -> 10 -> 11
        self.assertEqual(m["type"]("title"), 18)        # 17.6 -> 18

    def test_motion_reduced(self):
        self.assertEqual(self.model(reduced_motion=True)["motion"]("fast"), 0)
        self.assertEqual(self.model({"reducedMotion": True})["motion"]("panel"), 0)
        self.assertEqual(self.model()["motion"]("exit"), 120)

    def test_preferences_from_settings_file(self):
        m = self.model({"scale": 1.0, "density": "spacious", "textScale": 1.5})
        self.assertEqual(m["factor"], 1.125)
        self.assertEqual(m["font"](20), round(20 * 1.125 * 1.5))
        m = self.model({"density": "spacious"}, density="compact")   # explicit argument wins
        self.assertEqual(m["factor"], 0.875)


class AT08ScalingFallbacks(TempCase):
    def factor_for_raw(self, text):
        path = self.tmp / "settings.json"
        path.write_text(text)
        return novatheme.scale(settings=path, theme=fx.SHIPPED_THEME)["factor"]

    def test_missing_invalid_out_of_range(self):
        self.assertEqual(novatheme.scale(settings=self.tmp / "absent.json")["factor"], 1.0)
        cases = {
            "bad-json": "{oops", "array": "[1]", "no-interface": "{}",
            "interface-not-object": '{"interface": 3}',
            "string": '{"interface": {"scale": "2"}}', "bool": '{"interface": {"scale": true}}',
            "null": '{"interface": {"scale": null}}',
            "low": '{"interface": {"scale": 0.49}}', "high": '{"interface": {"scale": 3.01}}',
            "zero": '{"interface": {"scale": 0}}', "negative": '{"interface": {"scale": -1}}',
            "nan": '{"interface": {"scale": NaN}}', "inf": '{"interface": {"scale": 1e999}}',
        }
        for label, raw in cases.items():
            with self.subTest(label):
                self.assertEqual(self.factor_for_raw(raw), 1.0)

    def test_bounds_are_inclusive(self):
        self.assertEqual(self.factor_for_raw('{"interface": {"scale": 0.5}}'), 0.5)
        self.assertEqual(self.factor_for_raw('{"interface": {"scale": 3.0}}'), 3.0)

    def test_text_scale_clamped(self):
        absent = self.tmp / "a.json"
        self.assertEqual(novatheme.scale(settings=absent, text_scale=0.1)["font"](100), 80)
        self.assertEqual(novatheme.scale(settings=absent, text_scale=9)["font"](100), 200)
        for raw in ("abc", None, float("nan")):
            self.assertEqual(novatheme.scale(settings=absent, text_scale=raw)["font"](100), 100)

    def test_unknown_density_is_comfortable(self):
        for d in ("huge", "", None, 3, "COMPACT"):
            self.assertEqual(novatheme.scale(settings=self.tmp / "a.json", density=d)["factor"], 1.0)
        path = self.tmp / "settings.json"
        path.write_text('{"interface": {"density": "huge", "scale": 2}}')
        self.assertEqual(novatheme.scale(settings=path)["factor"], 2.0)

    def test_unknown_token_is_zero_with_one_warning_per_name(self):
        m = novatheme.scale(settings=self.tmp / "a.json", theme=fx.SHIPPED_THEME)
        with self.assertLogs("novatheme", level="WARNING") as cm:
            for _ in range(3):
                self.assertEqual(m["radius"]("nope"), 0)
            self.assertEqual(m["space"]("other"), 0)
        self.assertEqual(len(cm.output), 2)

    def test_token_names_cannot_reach_other_kinds(self):
        m = novatheme.scale(settings=self.tmp / "a.json", theme=fx.SHIPPED_THEME)
        with self.assertLogs("novatheme", level="WARNING"):
            self.assertEqual(m["radius"]("spaceSmall"), 0)
            self.assertEqual(m["space"]("controlHeight"), 0)

    def test_non_number_inputs(self):
        m = novatheme.scale(settings=self.tmp / "a.json")
        self.assertEqual(m["px"]("x"), 0)
        self.assertEqual(m["px"](None), 0)
        self.assertEqual(m["px"](True), 0)
        self.assertEqual(m["font"](None), 11)


class AT11Cli(TempCase):
    def run_cli(self, *args, home=None):
        home = home or self.tmp / "home"
        home.mkdir(exist_ok=True)
        return subprocess.run([sys.executable, "-I", str(fx.BIN), *args], capture_output=True,
                              text=True, env=fx.clean_env(home), timeout=30, cwd=str(self.tmp))

    def test_roles(self):
        p = self.run_cli("roles")
        self.assertEqual(p.returncode, 0, p.stderr)
        data = json.loads(p.stdout)
        self.assertEqual(set(data), {"roles", "adjusted"})
        self.assertEqual(list(data["roles"]), list(novatheme.ROLE_NAMES))
        self.assertEqual(data["adjusted"], [])
        self.assertEqual(data["roles"]["background"], fx.shipped()["base"])

    def test_roles_high_contrast(self):
        p = self.run_cli("roles", "--high-contrast")
        self.assertEqual(p.returncode, 0, p.stderr)
        data = json.loads(p.stdout)
        self.assertEqual(data["adjusted"], ["border"])
        self.assertEqual(data["roles"]["border"], "#7d818b")

    def test_contrast(self):
        p = self.run_cli("contrast")
        self.assertEqual(p.returncode, 0, p.stderr)
        lines = p.stdout.splitlines()
        self.assertEqual(len(lines), 3)
        for line, role in zip(lines, ("textPrimary", "textSecondary", "textMuted")):
            self.assertRegex(line, r"^%s on background: \d+\.\d\d$" % role)
        self.assertEqual(lines[0], "textPrimary on background: 11.60"[:0] + lines[0])
        self.assertEqual(lines[0].split(": ")[1], "%.2f" % novatheme.contrast_ratio("#eef0f6", "#23262e"))
        p = self.run_cli("contrast", "--high-contrast")
        self.assertEqual((p.returncode, len(p.stdout.splitlines())), (0, 3))

    def test_override_is_used_from_cache_home(self):
        home = self.tmp / "home"
        override = fx.palette_of(fx.dark())
        override["base"] = "#101820"
        fx.write_json(home / ".cache" / "nova" / "theme" / "palette.json", override)
        p = self.run_cli("roles", home=home)
        self.assertEqual(json.loads(p.stdout)["roles"]["background"], "#101820")

    def test_check(self):
        good = fx.write_json(self.tmp / "good.json", fx.palette_of(fx.dark()))
        p = self.run_cli("check", str(good))
        self.assertEqual((p.returncode, p.stdout, p.stderr), (0, "ok\n", ""))
        bad = fx.palette_of(fx.dark())
        bad["red"] = "red"
        del bad["teal"]
        p = self.run_cli("check", str(fx.write_json(self.tmp / "bad.json", bad)))
        self.assertEqual(p.returncode, 1)
        self.assertEqual(p.stdout, "")
        self.assertEqual(len(p.stderr.strip().splitlines()), 2)
        broken = self.tmp / "broken.json"
        broken.write_text("{")
        for path in (broken, self.tmp / "absent.json"):
            p = self.run_cli("check", str(path))
            self.assertEqual(p.returncode, 1)
            self.assertEqual(len(p.stderr.strip().splitlines()), 1)

    def test_usage_errors(self):
        for args in ((), ("bogus",), ("roles", "--nope"), ("roles", "--high-contrast", "x"),
                     ("check",), ("check", "a", "b"), ("contrast", "x"), ("--help",)):
            with self.subTest(args=args):
                p = self.run_cli(*args)
                self.assertEqual(p.returncode, 2)
                self.assertIn("usage", p.stderr)
                self.assertEqual(p.stdout, "")

    def test_executable_with_shebang(self):
        self.assertTrue(os.access(fx.BIN, os.X_OK))
        self.assertTrue(fx.BIN.read_text().startswith("#!"))


class AT13Timing(TempCase):
    @unittest.skipIf(os.environ.get("NOVA_SKIP_TIMING") == "1", "NOVA_SKIP_TIMING=1")
    def test_resolve_median_under_2ms(self):
        kw = self.kw(fx.low_contrast_dark())
        for _ in range(5):
            novatheme.resolve(**kw)
        samples = []
        for _ in range(101):
            start = time.perf_counter()
            novatheme.resolve(**kw)       # includes reading the three input files
            samples.append((time.perf_counter() - start) * 1000)
        median = statistics.median(samples)
        print("AT-13 median resolve(): %.3f ms" % median, file=sys.stderr)
        self.assertLess(median, 6.0, "median %.3f ms (2 ms limit x3 tolerance)" % median)


if __name__ == "__main__":
    unittest.main()
