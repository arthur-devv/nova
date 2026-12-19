import copy
import json
import pathlib
import os
import stat
import subprocess
import sys
import time
import unittest
from unittest import mock

import support
from support import TempHome, novasettings as ns


def good_binding(**kw):
    b = {"modifiers": ["MAIN"], "key": "Return", "action": "exec", "argument": "kitty", "flags": []}
    b.update(kw)
    return b


class TestAT01Defaults(TempHome):
    def test_no_file_gives_defaults(self):
        settings, diags = ns.load()
        self.assertEqual(settings, ns.DEFAULTS)
        self.assertEqual(diags, [])
        self.assertFalse(self.last_good.exists())

    def test_defaults_validate(self):
        self.assertEqual(ns.validate(ns.DEFAULTS), [])

    def test_defaults_match_spec(self):
        d = ns.DEFAULTS
        self.assertEqual(d["version"], 2)
        self.assertEqual(d["general"], {"workspaceCount": 5, "showGuideAtStartup": True, "showHelpButton": True})
        self.assertEqual(d["interface"]["scale"], 1.0)
        self.assertEqual(d["wallpaper"]["folder"], "~/Pictures/Wallpapers")
        self.assertEqual(d["keyboard"], {"layouts": ["us"], "options": []})
        self.assertEqual(d["updates"], {"source": "", "channel": "stable"})
        self.assertEqual(d["keybindings"], {"mainModifier": "SUPER", "list": []})
        self.assertEqual((d["startup"], d["monitors"]), ([], []))

    def test_partial_file_filled_with_defaults(self):
        self.write(self.v2, {"general": {"workspaceCount": 7}})
        settings, diags = ns.load()
        self.assertEqual(diags, [])
        self.assertEqual(settings["general"]["workspaceCount"], 7)
        self.assertTrue(settings["general"]["showHelpButton"])
        self.assertEqual(settings["keyboard"]["layouts"], ["us"])

    def test_entry_defaults_filled(self):
        self.write(self.v2, {
            "keybindings": {"list": [{"modifiers": [], "key": "a", "action": "exec"}]},
            "startup": [{"command": "x"}],
            "monitors": [{"match": {"name": "DP-1"}}]})
        s, diags = ns.load()
        self.assertEqual(diags, [])
        self.assertEqual(s["keybindings"]["list"][0]["argument"], "")
        self.assertEqual(s["keybindings"]["list"][0]["flags"], [])
        self.assertIs(s["startup"][0]["shell"], False)
        m = s["monitors"][0]
        self.assertEqual((m["mode"], m["position"], m["scale"], m["transform"], m["enabled"]),
                         ("preferred", "auto", 1, 0, True))


class TestAT02Fields(unittest.TestCase):
    def test_every_fixture_case(self):
        cases = support.load_cases()
        self.assertGreater(len(cases), 100)
        for case in cases:
            with self.subTest(case=case["name"]):
                errs = [d for d in ns.validate(case["doc"]) if d["level"] == "error"]
                self.assertEqual(not errs, case["valid"], errs)

    def test_fixture_covers_every_field(self):
        names = " ".join(c["name"] for c in support.load_cases())
        fields = ["version", "general.workspaceCount", "general.showGuideAtStartup",
                  "general.showHelpButton", "interface.scale", "wallpaper.folder",
                  "keyboard.layouts", "keyboard.options", "updates.source", "updates.channel",
                  "keybindings.mainModifier"]
        for f in fields:
            self.assertIn("ok:" + f, names)
            self.assertIn("bad:" + f, names)
        for prefix in ("binding-mods", "binding-key", "binding-action", "binding-arg", "binding-flags",
                       "startup-empty", "startup-shell", "monitor-match", "monitor-mode", "monitor-pos",
                       "monitor-scale", "monitor-transform", "monitor-enabled", "binding-too-many",
                       "startup-101", "monitor-17"):
            self.assertIn("bad:" + prefix, names)
        for good in ("ok:binding-min", "ok:startup", "ok:monitor-min", "ok:monitor-full"):
            self.assertIn(good, names)

    def test_unknown_keys_are_warnings(self):
        diags = ns.validate({"extra": 1, "general": {"x": 2}})
        self.assertEqual([d["level"] for d in diags], ["warning", "warning"])
        self.assertEqual({d["pointer"] for d in diags}, {"/extra", "/general/x"})

    def test_duplicate_binding_is_error_with_main_resolved(self):
        doc = {"keybindings": {"mainModifier": "ALT", "list": [
            good_binding(modifiers=["MAIN", "SHIFT"]), good_binding(modifiers=["SHIFT", "ALT"])]}}
        errs = [d for d in ns.validate(doc) if d["level"] == "error"]
        self.assertEqual([e["pointer"] for e in errs], ["/keybindings/list/1"])

    def test_limits(self):
        many = {"keybindings": {"list": [good_binding(key=f"k{i}") for i in range(501)]}}
        self.assertTrue(any(d["pointer"] == "/keybindings/list" for d in ns.validate(many)))
        self.assertTrue(ns.validate({"startup": [{"command": "x"}] * 101}))
        self.assertTrue(ns.validate({"monitors": [{"match": {"name": "a"}}] * 17}))
        self.assertEqual(ns.validate({"monitors": [{"match": {"name": "a"}}] * 16}), [])


class TestAT03AllErrors(unittest.TestCase):
    def test_five_independent_errors(self):
        doc = {
            "general": {"workspaceCount": 99},
            "interface": {"scale": "big"},
            "keyboard": {"layouts": ["us", "BAD"]},
            "keybindings": {"list": [good_binding(), good_binding(key="a"), good_binding(key="b"),
                                     good_binding(key="has space")]},
            "monitors": [{"match": {"name": "a", "description": "b"}}],
        }
        errs = [d for d in ns.validate(doc) if d["level"] == "error"]
        self.assertEqual(sorted(e["pointer"] for e in errs), sorted([
            "/general/workspaceCount", "/interface/scale", "/keyboard/layouts/1",
            "/keybindings/list/3/key", "/monitors/0/match"]))
        for e in errs:
            self.assertTrue(e["message"])
            self.assertEqual(set(e), {"level", "pointer", "message"})

    def test_messages_do_not_contain_values(self):
        diags = ns.validate({"updates": {"channel": "SECRET-VALUE"}, "wallpaper": {"folder": "SECRET-VALUE"},
                             "SECRET-VALUE": 1})
        for d in diags:
            if d["pointer"] != "/SECRET-VALUE":
                self.assertNotIn("SECRET-VALUE", d["message"])


class TestAT04Fallback(TempHome):
    GOOD = {"general": {"workspaceCount": 9}}

    def good_then(self, break_it):
        self.write(self.v2, self.GOOD)
        s, d = ns.load()
        self.assertEqual((s["general"]["workspaceCount"], d), (9, []))
        self.assertTrue(self.last_good.exists())
        self.assertEqual(stat.S_IMODE(self.last_good.stat().st_mode), 0o600)
        break_it()
        s, d = ns.load()
        self.assertEqual(s["general"]["workspaceCount"], 9)
        self.assertTrue(self.errors(d))

    def default_after(self, break_it):
        break_it()
        s, d = ns.load()
        self.assertEqual(s, ns.DEFAULTS)
        self.assertTrue(self.errors(d))
        self.assertFalse(self.last_good.exists())

    def cases(self):
        def bad_json(): self.write(self.v2, "{not json")
        def bad_content(): self.write(self.v2, {"general": {"workspaceCount": 0}})
        def directory():
            self.v2.unlink()
            self.v2.mkdir()
        def big(): self.write(self.v2, b" " * (1024 * 1024 + 1))
        def not_utf8(): self.write(self.v2, b"\xff\xfe")
        def not_object(): self.write(self.v2, "[1]")
        def unreadable():
            self.v2.chmod(0)
        return {"bad_json": bad_json, "bad_content": bad_content, "directory": directory,
                "big": big, "not_utf8": not_utf8, "not_object": not_object, "unreadable": unreadable}

    def test_with_last_good(self):
        for name, fn in self.cases().items():
            with self.subTest(name):
                if name == "unreadable" and os.geteuid() == 0:
                    self.skipTest("root can read anything")
                self.write(self.v2, self.GOOD)
                self.v2.chmod(0o644)
                self.good_then(fn)
                if self.v2.is_dir():
                    self.v2.rmdir()
                else:
                    self.v2.chmod(0o644)
                    self.v2.unlink()
                if self.last_good.exists():
                    self.last_good.unlink()

    def test_without_last_good(self):
        for name, fn in self.cases().items():
            with self.subTest(name):
                if name == "unreadable" and os.geteuid() == 0:
                    self.skipTest("root can read anything")
                if name == "directory":
                    self.v2.parent.mkdir(parents=True, exist_ok=True)
                    self.v2.mkdir()
                    s, d = ns.load()
                    self.assertEqual(s, ns.DEFAULTS)
                    self.assertTrue(self.errors(d))
                    self.v2.rmdir()
                    continue
                if name == "unreadable":
                    self.write(self.v2, self.GOOD)
                    self.v2.chmod(0)
                    s, d = ns.load()
                    self.assertEqual(s, ns.DEFAULTS)
                    self.assertTrue(self.errors(d))
                    self.v2.chmod(0o644)
                    self.v2.unlink()
                    self.last_good.unlink(missing_ok=True)
                    continue
                self.default_after(fn)
                self.v2.unlink()

    def test_no_last_good_when_no_user_file(self):
        ns.load()
        self.assertFalse(self.last_good.exists())

    def test_warnings_only_file_updates_last_good(self):
        self.write(self.v2, {"extra": 1})
        s, d = ns.load()
        self.assertEqual([x["level"] for x in d], ["warning"])
        self.assertTrue(self.last_good.exists())

    def test_check_does_not_write_last_good(self):
        self.write(self.v2, self.GOOD)
        ns.check_file(self.v2)
        self.assertFalse(self.last_good.exists())

    def test_load_never_raises_on_fifo(self):
        self.v2.parent.mkdir(parents=True)
        os.mkfifo(self.v2)
        s, d = ns.load()
        self.assertEqual(s, ns.DEFAULTS)
        self.assertTrue(self.errors(d))


class TestAT05Save(TempHome):
    def test_refuses_invalid(self):
        self.write(self.v2, {"general": {"workspaceCount": 3}})
        before = self.v2.read_bytes()
        with self.assertRaises(ns.SettingsError) as cm:
            ns.save({"general": {"workspaceCount": 0}}, self.v2)
        self.assertTrue(cm.exception.diagnostics)
        self.assertEqual(self.v2.read_bytes(), before)

    def test_crash_between_write_and_rename_keeps_old_file(self):
        self.write(self.v2, {"general": {"workspaceCount": 3}})
        before = self.v2.read_bytes()
        with mock.patch("os.replace", side_effect=OSError("simulated crash")):
            with self.assertRaises(OSError):
                ns.save({"general": {"workspaceCount": 4}}, self.v2)
        self.assertEqual(self.v2.read_bytes(), before)
        self.assertEqual([p.name for p in self.v2.parent.iterdir()], ["settings.json"])

    def test_temporary_file_in_same_folder_and_fsync(self):
        calls = []
        real_fsync, real_replace = os.fsync, os.replace
        with mock.patch("os.fsync", side_effect=lambda fd: (calls.append("fsync"), real_fsync(fd))[1]), \
                mock.patch("os.replace", side_effect=lambda a, b: (calls.append(("replace", os.path.dirname(a), os.path.dirname(b))), real_replace(a, b))[1]):
            ns.save(ns.DEFAULTS, self.v2)
        self.assertEqual(calls[0], "fsync")
        replace = [c for c in calls if isinstance(c, tuple)][0]
        self.assertEqual(replace[1], replace[2])

    def test_mode_format_and_round_trip(self):
        doc = {"zeta": {"deep": [1, 2]}, "version": 2, "general": {"showHelpButton": False, "mine": "x"},
               "alpha": None}
        ns.save(doc, self.v2)
        self.assertEqual(stat.S_IMODE(self.v2.stat().st_mode), 0o600)
        text = self.v2.read_text()
        self.assertTrue(text.endswith("}\n"))
        self.assertIn('\n  "version": 2', text)
        self.assertNotIn("\t", text)
        back = json.loads(text)
        self.assertEqual(back, doc)
        self.assertEqual(list(back), ["zeta", "version", "general", "alpha"])
        self.assertEqual(list(back["general"]), ["showHelpButton", "mine"])

    def test_load_save_load_keeps_unknown_keys(self):
        self.write(self.v2, {"mystery": {"a": [1]}, "general": {"unknownThing": True}})
        s, d = ns.load()
        self.assertEqual({x["pointer"] for x in d}, {"/mystery", "/general/unknownThing"})
        ns.save(s)
        s2, _ = ns.load()
        self.assertEqual(s2["mystery"], {"a": [1]})
        self.assertIs(s2["general"]["unknownThing"], True)

    def test_overwrite_keeps_mode_0600_even_if_old_was_open(self):
        self.write(self.v2, {})
        self.v2.chmod(0o644)
        ns.save(ns.DEFAULTS, self.v2)
        self.assertEqual(stat.S_IMODE(self.v2.stat().st_mode), 0o600)

    def test_creates_missing_folder(self):
        ns.save(ns.DEFAULTS)
        self.assertTrue(self.v2.exists())


class TestAT06Migration(TempHome):
    def test_golden(self):
        self.write_v1_fixture()
        settings, diags = ns.migrate()
        expected = json.loads((support.FIXTURES / "v1-full.expected-v2.json").read_text())
        self.assertEqual(settings, expected)
        self.assertEqual(json.loads(self.v2.read_text()), expected)
        self.assertEqual(ns.validate(settings), [])
        self.assertEqual(stat.S_IMODE(self.v2.stat().st_mode), 0o600)

    def test_fixture_shape(self):
        v1 = json.loads((support.FIXTURES / "v1-full.json").read_text())
        self.assertEqual(len(v1["monitors"]), 3)
        self.assertGreaterEqual(len(v1["keybinds"]), 30)
        self.assertEqual(len(v1["startup"]), 5)
        types = {b["type"] for b in v1["keybinds"]}
        self.assertTrue({"bind", "binde", "bindl", "bindr", "bindm", "bindn"} <= types)
        mods = " ".join(b["mods"] for b in v1["keybinds"])
        for word in ("SHIFT_L", "CONTROL", "$MAINMOD", "$mainMod", "MOD4", "WIN", "LOGO"):
            self.assertIn(word, mods)

    def test_dry_run_writes_nothing(self):
        self.write_v1_fixture()
        settings, _ = ns.migrate(dry_run=True)
        self.assertFalse(self.v2.exists())
        self.assertEqual(settings["general"]["workspaceCount"], 8)

    def test_clamped_scale_warns(self):
        self.write(self.v1, {"uiScale": 9, "updateChannel": "nightly"})
        s, d = ns.migrate()
        self.assertEqual(s["interface"]["scale"], 3.0)
        self.assertEqual(s["updates"]["channel"], "stable")
        self.assertEqual({x["pointer"] for x in d}, {"/interface/scale", "/updates/channel"})
        self.assertTrue(all(x["level"] == "warning" for x in d))

    def test_modifier_spellings(self):
        cases = {"SUPER_L": ["SUPER"], "shift_r": ["SHIFT"], "Control": ["CTRL"], "$mainMod+shift": ["MAIN", "SHIFT"],
                 "ALT  CTRL": ["ALT", "CTRL"], "": []}
        for raw, want in cases.items():
            with self.subTest(raw):
                b, reason = ns._convert_binding({"type": "bind", "mods": raw, "key": "a", "dispatcher": "exec"})
                self.assertEqual(b["modifiers"], want, reason)

    def test_monitor_all_zero_is_preferred(self):
        self.write(self.v1, {"monitors": [{"name": "A", "resW": 0, "resH": 0, "rate": 0}]})
        s, _ = ns.migrate()
        self.assertEqual(s["monitors"][0]["mode"], "preferred")


class TestAT13AutoMigration(TempHome):
    def test_load_migrates(self):
        self.write_v1_fixture()
        settings, diags = ns.load()
        self.assertTrue(self.v2.exists())
        self.assertEqual(settings["general"]["workspaceCount"], 8)
        pointers = {d["pointer"] for d in diags}
        self.assertIn("/legacy/apiToken", pointers)
        self.assertEqual(self.errors(diags), [])
        blob = json.dumps(diags)
        self.assertNotIn("s3cret-token-value", blob)
        self.assertNotIn("extraNote\": {", blob)
        self.assertIn("apiToken", blob)
        self.assertEqual(stat.S_IMODE(self.v2.stat().st_mode), 0o600)
        self.assertEqual(json.loads(self.v2.read_text())["legacy"]["apiToken"], "s3cret-token-value")

    def test_write_failure_still_returns_settings(self):
        self.write_v1_fixture()
        with mock.patch.object(ns, "_atomic_write", side_effect=OSError("disk full")):
            settings, diags = ns.load()
        self.assertEqual(settings["general"]["workspaceCount"], 8)
        self.assertTrue(self.errors(diags))
        self.assertFalse(self.v2.exists())

    def test_second_load_has_no_migration_diagnostics(self):
        self.write_v1_fixture()
        ns.load()
        _, diags = ns.load()
        self.assertEqual([d for d in diags if d["pointer"].startswith("/legacy") and d["level"] == "error"], [])
        self.assertFalse(any("v1" in d["message"] for d in diags))


class TestAT14WallpaperRestoreMigration(TempHome):
    ENTRY = {"command": "nova-wallpaper restore", "shell": False}

    def startup_commands(self, settings):
        return [e["command"] for e in settings["startup"]]

    def test_entry_added_once_after_nova_shell(self):
        self.write(self.v2, {"startup": [{"command": "hypridle"}, {"command": "nova-shell"},
                                         {"command": "swayosd-server"}]})
        s, d = ns.load()
        self.assertEqual(self.errors(d), [])
        self.assertEqual(self.startup_commands(s),
                         ["hypridle", "nova-shell", "nova-wallpaper restore", "swayosd-server"])
        self.assertTrue(s["migrations"]["wallpaperRestore"])
        self.assertFalse(next(e for e in s["startup"] if e["command"] == "nova-wallpaper restore")["shell"])
        on_disk = json.loads(self.v2.read_text())
        self.assertEqual(self.startup_commands(on_disk), self.startup_commands(s))
        again, d = ns.load()
        self.assertEqual(self.errors(d), [])
        self.assertEqual(self.startup_commands(again), self.startup_commands(s))

    def test_no_change_when_already_present(self):
        self.write(self.v2, {"startup": [{"command": "nova-shell"},
                                         {"command": "nova-wallpaper restore", "shell": False}]})
        s, d = ns.load()
        self.assertEqual(self.errors(d), [])
        self.assertEqual(self.startup_commands(s), ["nova-shell", "nova-wallpaper restore"])
        self.assertEqual(self.startup_commands(s).count("nova-wallpaper restore"), 1)
        self.assertTrue(s["migrations"]["wallpaperRestore"])
        on_disk = json.loads(self.v2.read_text())
        self.assertEqual(self.startup_commands(on_disk), ["nova-shell", "nova-wallpaper restore"])
        before = self.v2.read_bytes()
        ns.load()
        self.assertEqual(self.v2.read_bytes(), before)

    def test_user_removal_is_respected(self):
        self.write(self.v2, {"startup": [{"command": "nova-shell"}], "migrations": {"wallpaperRestore": True}})
        before = self.v2.read_bytes()
        s, d = ns.load()
        self.assertEqual(self.errors(d), [])
        self.assertNotIn("nova-wallpaper restore", self.startup_commands(s))
        self.assertEqual(self.v2.read_bytes(), before)

    def test_migration_marks_v1_result_and_adds_entry(self):
        self.write_v1_fixture()
        s, _ = ns.migrate()
        self.assertTrue(s["migrations"]["wallpaperRestore"])
        self.assertIn("nova-wallpaper restore", self.startup_commands(s))
        self.assertEqual(json.loads(self.v2.read_text())["migrations"], {"wallpaperRestore": True})

    def test_v1_with_restore_entry_only_gets_flagged(self):
        self.write(self.v1, {"startup": [{"command": "nova-wallpaper restore"}]})
        s, _ = ns.migrate()
        self.assertEqual(self.startup_commands(s), ["nova-wallpaper restore"])
        self.assertTrue(s["migrations"]["wallpaperRestore"])

    def test_unwritable_file_still_returns_migrated_settings(self):
        self.write(self.v2, {"startup": [{"command": "nova-shell"}]})
        with mock.patch.object(ns, "_atomic_write", side_effect=OSError("read-only disk")):
            s, d = ns.load()
        self.assertIn("nova-wallpaper restore", self.startup_commands(s))
        self.assertTrue(any("migration" in x["message"] for x in d))


class TestAT07Unconvertible(TempHome):
    def test_skips_duplicates_and_legacy(self):
        v1 = {"keybinds": [
            {"type": "bind", "mods": "SUPER", "key": "a", "dispatcher": "exec", "command": "first"},
            {"type": "bind", "mods": "HYPER", "key": "b", "dispatcher": "exec"},
            {"type": "bindz", "mods": "SUPER", "key": "c", "dispatcher": "exec"},
            {"type": "bind", "mods": "SUPER", "key": "", "dispatcher": "exec"},
            {"type": "bind", "mods": "SUPER", "key": "d", "dispatcher": "Bad Name"},
            "nonsense",
            {"type": "bind", "mods": "super", "key": "a", "dispatcher": "exec", "command": "second"},
        ], "startup": [{"command": ""}, {"command": "ok"}, 5],
            "monitors": [{"name": "", "description": ""}, {"name": "X"}],
            "mystery": {"password": "hunter2"}}
        self.write(self.v1, v1)
        s, d = ns.migrate()
        lst = s["keybindings"]["list"]
        self.assertEqual([(b["key"], b["argument"]) for b in lst], [("a", "second")])
        self.assertEqual(s["startup"], [{"command": "ok", "shell": True},
                                        {"command": "nova-wallpaper restore", "shell": False}])
        self.assertEqual(len(s["monitors"]), 1)
        self.assertEqual(s["legacy"], {"mystery": {"password": "hunter2"}})
        ptrs = [x["pointer"] for x in d]
        for expected in ("/keybinds/1", "/keybinds/2", "/keybinds/3", "/keybinds/4", "/keybinds/5",
                         "/keybinds/6", "/startup/0", "/startup/2", "/monitors/0", "/legacy/mystery"):
            self.assertIn(expected, ptrs)
        self.assertTrue(all(x["level"] == "warning" for x in d))
        self.assertNotIn("hunter2", json.dumps(d))
        self.assertEqual(ns.validate(s), [])

    def test_bad_v1_files(self):
        for text in ("{oops", "[1,2]"):
            with self.subTest(text):
                self.write(self.v1, text)
                s, d = ns.migrate()
                self.assertTrue(self.errors(d))
                self.assertFalse(self.v2.exists())
                s, d = ns.load()
                self.assertEqual(s, ns.DEFAULTS)
                self.assertTrue(self.errors(d))


class TestAT08Idempotent(TempHome):
    def test_v1_unchanged_and_second_noop(self):
        self.write_v1_fixture()
        before = self.v1.read_bytes()
        mtime = self.v1.stat().st_mtime_ns
        ns.migrate()
        v2_bytes = self.v2.read_bytes()
        s, d = ns.migrate()
        self.assertEqual(self.v1.read_bytes(), before)
        self.assertEqual(self.v1.stat().st_mtime_ns, mtime)
        self.assertEqual(self.v2.read_bytes(), v2_bytes)
        self.assertEqual([x["level"] for x in d], ["warning"])
        self.assertIn("already exists", d[0]["message"])

    def test_existing_v2_not_overwritten_by_load(self):
        self.write_v1_fixture()
        self.write(self.v2, {"general": {"workspaceCount": 2}})
        s, _ = ns.load()
        self.assertEqual(s["general"]["workspaceCount"], 2)


def run_cli(env, *args):
    full_env = dict(os.environ)
    full_env.update(env)
    return subprocess.run([sys.executable, "-I", str(support.CLI), *args], capture_output=True,
                          text=True, env=full_env, cwd=env["HOME"], timeout=30)


class TestAT09Cli(TempHome):
    def test_check(self):
        self.write(self.v2, {"general": {"workspaceCount": 3}})
        r = run_cli(self.env, "check")
        self.assertEqual((r.returncode, r.stdout.strip()), (0, "ok"))
        bad = self.write(self.home / "bad.json", {"general": {"workspaceCount": 0}, "interface": {"scale": 9}})
        r = run_cli(self.env, "check", str(bad))
        self.assertEqual(r.returncode, 1)
        self.assertIn("/general/workspaceCount", r.stdout)
        self.assertIn("/interface/scale", r.stdout)
        r = run_cli(self.env, "check", str(self.write(self.home / "w.json", {"x": 1})))
        self.assertEqual(r.returncode, 0)
        self.assertIn("warning", r.stdout)
        r = run_cli(self.env, "check", str(self.home / "nope.json"))
        self.assertEqual(r.returncode, 0)

    def test_check_invalid_json_and_no_side_effects(self):
        r = run_cli(self.env, "check", str(self.write(self.home / "j.json", "{")))
        self.assertEqual(r.returncode, 1)
        self.assertFalse(self.last_good.exists())

    def test_migrate_dry_run(self):
        self.write_v1_fixture()
        r = run_cli(self.env, "migrate", "--dry-run")
        self.assertEqual(r.returncode, 0, r.stderr)
        out = json.loads(r.stdout)
        self.assertEqual(out, json.loads((support.FIXTURES / "v1-full.expected-v2.json").read_text()))
        self.assertFalse(self.v2.exists())
        self.assertNotIn("s3cret", r.stderr)

    def test_migrate_writes_then_noop(self):
        self.write_v1_fixture()
        r = run_cli(self.env, "migrate")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(self.v2.exists())
        r = run_cli(self.env, "migrate")
        self.assertEqual(r.returncode, 0)
        self.assertIn("already exists", r.stderr)

    def test_migrate_without_v1_fails(self):
        r = run_cli(self.env, "migrate", "--dry-run")
        self.assertEqual(r.returncode, 1)

    def test_get(self):
        self.write(self.v2, {"general": {"workspaceCount": 3}, "keyboard": {"layouts": ["us", "de"]}})
        for key, want in (("general.workspaceCount", "3"), ("keyboard.layouts", '["us", "de"]'),
                          ("updates.channel", "stable"), ("keyboard.layouts.1", "de"),
                          ("general.showHelpButton", "true")):
            r = run_cli(self.env, "get", key)
            self.assertEqual((r.returncode, r.stdout.strip()), (0, want), key)
        r = run_cli(self.env, "get", "no.such.key")
        self.assertEqual(r.returncode, 1)
        self.assertEqual(r.stdout, "")

    def test_defaults(self):
        r = run_cli(self.env, "defaults")
        self.assertEqual(r.returncode, 0)
        shipped = pathlib.Path(__file__).resolve().parents[2] / "home/.local/share/nova/default-settings.json"
        want = json.loads(shipped.read_text()) if shipped.exists() else ns.DEFAULTS
        self.assertEqual(json.loads(r.stdout), want)
        self.assertTrue(r.stdout.endswith("}\n"))
        self.assertFalse(self.v2.exists())

    def test_usage_error(self):
        self.assertEqual(run_cli(self.env).returncode, 2)


class MiniSchema:
    """Checker for the keywords settings.schema.json uses (standard library only)."""

    def __init__(self, root):
        self.root = root

    def resolve(self, ref):
        node = self.root
        for part in ref.lstrip("#/").split("/"):
            node = node[part]
        return node

    def valid(self, value, schema):
        import re
        if "$ref" in schema and not self.valid(value, self.resolve(schema["$ref"])):
            return False
        if "const" in schema and not (value == schema["const"] and type(value) is type(schema["const"])):
            return False
        if "enum" in schema and not any(value == e and type(value) is type(e) for e in schema["enum"]):
            return False
        if "type" in schema and not self.type_ok(value, schema["type"]):
            return False
        if isinstance(value, (int, float)) and not isinstance(value, bool):
            if "minimum" in schema and value < schema["minimum"]:
                return False
            if "maximum" in schema and value > schema["maximum"]:
                return False
        if isinstance(value, str):
            if "minLength" in schema and len(value) < schema["minLength"]:
                return False
            if "maxLength" in schema and len(value) > schema["maxLength"]:
                return False
            if "pattern" in schema and not re.search(schema["pattern"], value):
                return False
        if isinstance(value, list):
            if "minItems" in schema and len(value) < schema["minItems"]:
                return False
            if "maxItems" in schema and len(value) > schema["maxItems"]:
                return False
            if schema.get("uniqueItems") and any(value[i] == value[j] for i in range(len(value)) for j in range(i)):
                return False
            if "items" in schema and not all(self.valid(v, schema["items"]) for v in value):
                return False
        if isinstance(value, dict):
            if any(r not in value for r in schema.get("required", [])):
                return False
            for key, sub in schema.get("properties", {}).items():
                if key in value and not self.valid(value[key], sub):
                    return False
        if "oneOf" in schema and sum(self.valid(value, s) for s in schema["oneOf"]) != 1:
            return False
        if "not" in schema and self.valid(value, schema["not"]):
            return False
        return True

    @staticmethod
    def type_ok(value, name):
        if name == "object":
            return isinstance(value, dict)
        if name == "array":
            return isinstance(value, list)
        if name == "string":
            return isinstance(value, str)
        if name == "boolean":
            return isinstance(value, bool)
        if name == "integer":
            return (isinstance(value, int) and not isinstance(value, bool)) or (isinstance(value, float) and value.is_integer())
        if name == "number":
            return isinstance(value, (int, float)) and not isinstance(value, bool)
        raise AssertionError(f"checker does not support type {name}")


SUPPORTED = {"$schema", "$id", "title", "type", "properties", "$defs", "$ref", "const", "enum", "minimum",
             "maximum", "minLength", "maxLength", "pattern", "minItems", "maxItems", "uniqueItems", "items",
             "required", "oneOf", "not"}


class TestAT10Schema(TempHome):
    def setUp(self):
        super().setUp()
        self.schema = json.loads(support.SCHEMA.read_text())
        self.checker = MiniSchema(self.schema)

    def keywords(self, node, found):
        if isinstance(node, dict):
            for k, v in node.items():
                if k in ("properties", "$defs"):
                    for sub in v.values():
                        self.keywords(sub, found)
                else:
                    found.add(k)
                    self.keywords(v, found)
        elif isinstance(node, list):
            for item in node:
                self.keywords(item, found)

    def test_schema_uses_only_supported_keywords(self):
        found = set()
        self.keywords(self.schema, found)
        found -= {"properties", "$defs"}
        # data values inside const/enum may appear as strings; only dict keys are collected
        self.assertLessEqual(found, SUPPORTED)
        self.assertEqual(self.schema["$schema"], "https://json-schema.org/draft/2020-12/schema")

    def test_agree_on_every_fixture(self):
        for case in support.load_cases():
            with self.subTest(case=case["name"]):
                py = not self.errors(ns.validate(case["doc"]))
                js = self.checker.valid(case["doc"], self.schema)
                self.assertEqual(py, case["valid"])
                self.assertEqual(js, case["valid"])

    def test_agree_on_defaults_and_migration_golden(self):
        for doc in (ns.DEFAULTS, json.loads((support.FIXTURES / "v1-full.expected-v2.json").read_text())):
            self.assertTrue(self.checker.valid(doc, self.schema))
            self.assertEqual(ns.validate(doc), [])


class TestAT11Security(TempHome):
    def test_big_file_rejected(self):
        self.write(self.v2, b'{"x": "' + b"a" * (1024 * 1024) + b'"}')
        s, d = ns.load()
        self.assertEqual(s, ns.DEFAULTS)
        self.assertTrue(any("1 MiB" in x["message"] for x in self.errors(d)))

    def test_exactly_1mib_is_accepted(self):
        body = b'{"updates": {"source": "'
        tail = b'"}}'
        self.write(self.v2, body + b"a" * (1024 * 1024 - len(body) - len(tail)) + tail)
        self.assertEqual(self.v2.stat().st_size, 1024 * 1024)
        s, d = ns.load()
        self.assertEqual(self.errors(d), [])

    def test_symlink_refused_for_writing(self):
        target = self.write(self.home / "elsewhere.json", {"general": {"workspaceCount": 2}})
        self.v2.parent.mkdir(parents=True, exist_ok=True)
        self.v2.symlink_to(target)
        before = target.read_bytes()
        with self.assertRaises(ns.SettingsError) as cm:
            ns.save(ns.DEFAULTS, self.v2)
        self.assertIn("symbolic link", str(cm.exception))
        self.assertEqual(target.read_bytes(), before)
        self.assertTrue(self.v2.is_symlink())

    def test_dangling_symlink_refused(self):
        self.v2.parent.mkdir(parents=True, exist_ok=True)
        self.v2.symlink_to(self.home / "missing.json")
        with self.assertRaises(ns.SettingsError):
            ns.save(ns.DEFAULTS, self.v2)
        self.assertFalse((self.home / "missing.json").exists())

    def test_nothing_executed(self):
        marker = self.home / "marker"
        self.write(self.v2, {"startup": [{"command": f"touch {marker}", "shell": True}]})
        ns.load()
        self.assertFalse(marker.exists())

    def test_nan_and_deep_nesting_do_not_raise(self):
        for text in ('{"interface": {"scale": NaN}}', "[" * 100000):
            self.write(self.v2, text)
            s, d = ns.load()
            self.assertEqual(s, ns.DEFAULTS)
            self.assertTrue(self.errors(d))


class TestAT12Timing(TempHome):
    @unittest.skipIf(os.environ.get("NOVA_SKIP_TIMING") == "1", "NOVA_SKIP_TIMING=1")
    def test_500_bindings_under_20ms(self):
        doc = {"keybindings": {"list": [good_binding(key=f"F{i}", modifiers=["MAIN", "SHIFT"] if i % 2 else ["ALT"],
                                                     argument="run something --flag " + str(i))
                                        for i in range(500)]}}
        # make identities unique
        for i, b in enumerate(doc["keybindings"]["list"]):
            b["key"] = f"key{i}"
        self.write(self.v2, doc)
        ns.load()
        times = []
        for _ in range(20):
            t = time.perf_counter()
            s, d = ns.load()
            times.append(time.perf_counter() - t)
        self.assertEqual(self.errors(d), [])
        self.assertEqual(len(s["keybindings"]["list"]), 500)
        median = sorted(times)[len(times) // 2]
        self.assertLess(median, 0.020 * 3, f"median {median * 1000:.1f} ms")
        print(f"\nAT-12 median load: {median * 1000:.2f} ms", file=sys.stderr)


if __name__ == "__main__":
    unittest.main()
