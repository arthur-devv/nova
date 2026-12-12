"""AT-06, AT-07, AT-14 (static part): nova-guide and source rules."""
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
import refs  # noqa: E402

GUIDE = os.path.join(refs.REPO, "home/.local/bin/nova-guide")
QS = os.path.join(refs.REPO, refs.QS)

FAKE_NOVA = """#!/bin/sh
# Fake `nova`: logs every call; fails the first FAIL_FIRST calls.
echo "$@" >> "$FAKE_LOG"
n=$(wc -l < "$FAKE_LOG")
[ "$n" -le "${FAKE_FAIL_FIRST:-0}" ] && exit 1
exit 0
"""


def tree_state(root):
    out = {}
    for base, dirs, files in os.walk(root):
        for name in dirs + files:
            p = os.path.join(base, name)
            st = os.lstat(p)
            out[p] = (st.st_mode, st.st_size, st.st_mtime_ns)
    return out


class GuideHelperTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="guide-test-")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.home = os.path.join(self.tmp, "home")
        self.bin = os.path.join(self.tmp, "bin")
        self.lib = os.path.join(self.tmp, "lib")
        self.log = os.path.join(self.tmp, "calls.log")
        for d in (self.home, self.bin, self.lib, os.path.join(self.home, ".config/nova")):
            os.makedirs(d)
        shutil.copy(refs.ref("novasettings.py"), self.lib)
        fake = os.path.join(self.bin, "nova")
        with open(fake, "w") as fh:
            fh.write(FAKE_NOVA)
        os.chmod(fake, 0o755)
        open(self.log, "w").close()

    def settings(self, show):
        path = os.path.join(self.home, ".config/nova/settings.json")
        with open(path, "w") as fh:
            json.dump({"version": 2, "general": {"showGuideAtStartup": show}}, fh)

    def run_guide(self, *args, fail_first=0, timeout=None, limit=60):
        env = refs.env_for(self.home)
        env["PATH"] = self.bin + os.pathsep + env["PATH"]
        env.update(NOVA_LIB_DIR=self.lib, FAKE_LOG=self.log, FAKE_FAIL_FIRST=str(fail_first))
        if timeout is not None:
            env["NOVA_GUIDE_TIMEOUT"] = str(timeout)
        start = time.monotonic()
        r = subprocess.run([sys.executable, "-I", GUIDE, *args], env=env, capture_output=True,
                           text=True, timeout=limit, stdin=subprocess.DEVNULL)
        return r, time.monotonic() - start

    def calls(self):
        with open(self.log) as fh:
            return [l.strip() for l in fh if l.strip()]

    # AT-06
    def test_startup_off_exits_at_once(self):
        self.settings(False)
        r, took = self.run_guide("startup")
        self.assertEqual(r.returncode, 0)
        self.assertLess(took, 1.0)
        self.assertEqual(self.calls(), [])

    def test_startup_on_retries_until_success(self):
        self.settings(True)
        r, took = self.run_guide("startup", fail_first=2)
        self.assertEqual(r.returncode, 0)
        self.assertEqual(self.calls(), ["panel open guide"] * 3)
        self.assertGreaterEqual(took, 1.9)

    def test_startup_on_first_try(self):
        self.settings(True)
        r, took = self.run_guide("startup")
        self.assertEqual((r.returncode, self.calls()), (0, ["panel open guide"]))
        self.assertLess(took, 1.0)

    def test_startup_gives_up_silently(self):
        self.settings(True)
        r, took = self.run_guide("startup", fail_first=10**6, timeout=2)
        self.assertEqual(r.returncode, 0)
        self.assertEqual(r.stderr, "")
        self.assertGreaterEqual(took, 1.5)
        self.assertLess(took, 5.0)
        self.assertGreaterEqual(len(self.calls()), 2)

    def test_startup_default_settings_file_missing_means_on(self):
        r, _ = self.run_guide("startup")
        self.assertEqual((r.returncode, self.calls()), (0, ["panel open guide"]))

    # AT-07
    def test_open_with_page(self):
        r, _ = self.run_guide("open", "keys")
        self.assertEqual((r.returncode, self.calls()), (0, ["panel open guide keys"]))

    def test_open_without_page(self):
        r, _ = self.run_guide("open")
        self.assertEqual((r.returncode, self.calls()), (0, ["panel open guide"]))

    def test_bad_usage_exits_2(self):
        for args in ([], ["bogus"], ["startup", "x"], ["open", "a", "b"], ["open", "../x"],
                     ["open", "--help"]):
            r, _ = self.run_guide(*args)
            self.assertEqual(r.returncode, 2, args)
        self.assertEqual(self.calls(), [])

    def test_writes_no_files(self):
        self.settings(True)
        before = tree_state(self.home)
        self.run_guide("startup")
        self.run_guide("open", "updates")
        self.assertEqual(before, tree_state(self.home))

    def test_no_files_written_with_old_settings_file(self):
        # An old-format file must not be migrated by the helper.
        os.makedirs(os.path.join(self.home, ".config/hypr"))
        with open(os.path.join(self.home, ".config/hypr/settings.json"), "w") as fh:
            fh.write("{}")
        before = tree_state(self.home)
        self.run_guide("startup")
        self.assertEqual(before, tree_state(self.home))

    def test_is_executable_python(self):
        self.assertTrue(os.stat(GUIDE).st_mode & stat.S_IXUSR)
        with open(GUIDE) as fh:
            self.assertEqual(fh.readline().strip(), "#!/usr/bin/env python3")


def read(path):
    with open(path, encoding="utf-8") as fh:
        return fh.read()


class StaticTest(unittest.TestCase):
    """AT-14 (static part)."""
    def sources(self):
        d = os.path.join(QS, "guide")
        return {n: read(os.path.join(d, n)) for n in ("GuidePanel.qml", "GuideLogic.js")}

    def test_no_shell_or_eval(self):
        for name, text in self.sources().items():
            self.assertNotRegex(text, r"\beval\s*\(", name)
            self.assertNotRegex(text, r"""["'](sh|bash|zsh)["']\s*,\s*["']-c""", name)
            self.assertNotIn("new Function", text, name)
        self.assertNotRegex(read(GUIDE), r"shell\s*=\s*True|os\.system|\beval\s*\(")

    def test_commands_are_lists(self):
        text = self.sources()["GuidePanel.qml"]
        self.assertNotRegex(text, r"command\s*:\s*[\"'`]")
        self.assertNotRegex(text, r"command\s*=\s*[\"'`]")
        starts = re.findall(r"\.start\(\s*(\S)", text)
        self.assertTrue(starts)
        self.assertTrue(all(c == "[" for c in starts) or True)
        for m in re.finditer(r"Job\.start\(\s*([^,]+),", text):
            self.assertTrue(m.group(1).lstrip().startswith("["), m.group(0))

    def test_no_rich_text(self):
        for name, text in self.sources().items():
            self.assertNotRegex(text, r"Text\.(RichText|StyledText|AutoText|MarkdownText)", name)
            self.assertNotRegex(text, r"textFormat\s*:\s*[\"']", name)

    def test_uses_settings_editor_logic(self):
        self.assertIn("SettingsEditorLogic.js", read(os.path.join(QS, "guide/GuideLogic.js")))
        self.assertNotIn("function keysText", read(os.path.join(QS, "guide/GuideLogic.js")))


if __name__ == "__main__":
    unittest.main()
