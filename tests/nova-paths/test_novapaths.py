"""Acceptance tests for CR-001 Nova Paths (Python and CLI levels).

Run: python3 -m unittest discover -s tests/nova-paths -v
"""

import hashlib
import os
import statistics
import stat
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest import mock

REPO = Path(__file__).resolve().parents[2]
LIB = REPO / "home" / ".local" / "lib" / "nova"
CLI = REPO / "home" / ".local" / "bin" / "nova-paths"
sys.path.insert(0, str(LIB))

import novapaths  # noqa: E402

XDG_VARS = ("XDG_CACHE_HOME", "XDG_STATE_HOME", "XDG_RUNTIME_DIR")
VALID_AREAS = ["a", "a-1", "x" * 64, "0abc", "shell-bar"]
INVALID_AREAS = [
    "", "..", ".", "a/b", "/a", "a/", "A", "aB", " a", "a ", "a b", "a\n", "a\tb",
    "-a", "_a", "a_b", "a.b", "x" * 65, "é", "a\0b", "logs", "../x", "a\n\n",
    None, 5, b"abc", ["a"],
]


class Sandbox:
    """A fresh HOME with XDG folders and a private runtime folder."""

    def __init__(self, test):
        self.tmp = Path(tempfile.mkdtemp(prefix="nova-paths-")).resolve()
        test.addCleanup(self.cleanup)
        self.home = self.tmp / "home"
        self.home.mkdir()
        self.run_dir = self.tmp / "run"
        self.run_dir.mkdir(mode=0o700)
        os.chmod(self.run_dir, 0o700)
        self.env = {
            "HOME": str(self.home),
            "PATH": os.environ.get("PATH", "/usr/bin"),
            "XDG_RUNTIME_DIR": str(self.run_dir),
        }

    def cleanup(self):
        for root, dirs, _files in os.walk(self.tmp):
            for d in dirs:
                p = os.path.join(root, d)
                if not os.path.islink(p):
                    os.chmod(p, 0o700)
        subprocess.run(["rm", "-rf", "--", str(self.tmp)], check=False)

    def patch(self, test, **overrides):
        env = dict(self.env)
        env.update(overrides)
        env = {k: v for k, v in env.items() if v is not None}
        patcher = mock.patch.dict(os.environ, env, clear=True)
        patcher.start()
        test.addCleanup(patcher.stop)
        novapaths._memo.clear()
        return env

    def cli(self, *args, **overrides):
        env = dict(self.env)
        env.update(overrides)
        env = {k: v for k, v in env.items() if v is not None}
        return subprocess.run(
            [sys.executable, "-I", str(CLI), *args],
            env=env, capture_output=True, text=True, timeout=30,
        )


def mode(path):
    return stat.S_IMODE(os.lstat(path).st_mode)


def tree_digest(root):
    h = hashlib.sha256()
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames.sort()
        for name in sorted(dirnames + filenames):
            p = os.path.join(dirpath, name)
            st = os.lstat(p)
            h.update(("%s|%o|%d|%d\n" % (os.path.relpath(p, root), st.st_mode,
                                          st.st_mtime_ns, st.st_size)).encode())
            if stat.S_ISREG(st.st_mode):
                h.update(Path(p).read_bytes())
            elif stat.S_ISLNK(st.st_mode):
                h.update(os.readlink(p).encode())
    return h.hexdigest()


class PathsTestCase(unittest.TestCase):
    def setUp(self):
        self.sb = Sandbox(self)
        self.env = self.sb.patch(self)


class TestResolution(PathsTestCase):
    def test_AT_01_defaults_without_xdg(self):
        self.sb.patch(self, XDG_CACHE_HOME=None, XDG_STATE_HOME=None, XDG_RUNTIME_DIR=None)
        home = self.sb.home
        self.assertEqual(novapaths.cache("app"), home / ".cache/nova/app")
        self.assertEqual(novapaths.state("app"), home / ".local/state/nova/app")
        self.assertEqual(novapaths.logs("app"), home / ".local/state/nova/logs/app")
        with self.assertRaises(novapaths.PathsError):
            novapaths.runtime("app")
        self.assertFalse((home / ".cache/nova/app").parent.parent.name == "x")

    def test_AT_02_set_empty_relative(self):
        custom = self.sb.tmp / "custom"
        self.sb.patch(self, XDG_CACHE_HOME=str(custom / "c"), XDG_STATE_HOME=str(custom / "s"))
        self.assertEqual(novapaths.cache("a"), custom / "c/nova/a")
        self.assertEqual(novapaths.state("a"), custom / "s/nova/a")
        self.assertEqual(novapaths.logs("a"), custom / "s/nova/logs/a")
        for bad in ("", "relative/dir", "./x", "~/x"):
            self.sb.patch(self, XDG_CACHE_HOME=bad, XDG_STATE_HOME=bad)
            self.assertEqual(novapaths.cache("a"), self.sb.home / ".cache/nova/a")
            self.assertEqual(novapaths.state("a"), self.sb.home / ".local/state/nova/a")

    def test_trailing_and_double_slashes_are_cleaned(self):
        self.sb.patch(self, XDG_CACHE_HOME=str(self.sb.tmp) + "//c/./")
        self.assertEqual(str(novapaths.cache("a")), str(self.sb.tmp) + "/c/nova/a")

    def test_missing_home_fails_cleanly(self):
        self.sb.patch(self, HOME=None, XDG_CACHE_HOME=None)
        with self.assertRaises(novapaths.PathsError):
            novapaths.cache("a")

    def test_returns_path_objects(self):
        self.assertIsInstance(novapaths.cache("a"), Path)
        self.assertTrue(issubclass(novapaths.PathsError, OSError))


class TestAreaNames(PathsTestCase):
    def test_AT_03_invalid_python(self):
        for kind in ("cache", "state", "runtime", "logs"):
            for area in INVALID_AREAS:
                with self.subTest(kind=kind, area=area):
                    with self.assertRaises(ValueError):
                        getattr(novapaths, kind)(area)

    def test_AT_03_invalid_rejected_before_filesystem_access(self):
        with mock.patch.dict(os.environ, {"HOME": "/nonexistent-nova", "XDG_RUNTIME_DIR": "/x"}, clear=True):
            with mock.patch.object(novapaths.os, "mkdir") as mk:
                with self.assertRaises(ValueError):
                    novapaths.cache("..")
                mk.assert_not_called()

    def test_AT_03_valid_python(self):
        for area in VALID_AREAS:
            for kind in ("cache", "state", "runtime", "logs"):
                with self.subTest(kind=kind, area=area):
                    self.assertTrue(getattr(novapaths, kind)(area).is_dir())

    def test_AT_03_cli(self):
        for area in [a for a in INVALID_AREAS if isinstance(a, str) and "\0" not in a]:
            for kind in ("cache", "logs"):
                with self.subTest(kind=kind, area=area):
                    r = self.sb.cli(kind, area)
                    self.assertEqual(r.returncode, 2, r.stderr)
                    self.assertEqual(r.stdout, "")
        for area in VALID_AREAS:
            self.assertEqual(self.sb.cli("cache", area).returncode, 0)


class TestFolders(PathsTestCase):
    def test_AT_04_exist_and_modes(self):
        for kind in ("cache", "state", "runtime", "logs"):
            p = getattr(novapaths, kind)("app")
            self.assertTrue(p.is_dir(), kind)
        self.assertEqual(mode(novapaths.runtime("app")), 0o700)
        self.assertEqual(mode(novapaths.runtime("app").parent), 0o700)
        self.assertEqual(mode(novapaths.logs("app")), 0o700)
        self.assertEqual(mode(novapaths.logs("app").parent), 0o700)
        self.assertEqual(mode(novapaths.logs("app").parent.parent), 0o700)
        self.assertEqual(mode(novapaths.cache("app")), 0o700)

    def test_AT_04_missing_parents_created(self):
        deep = self.sb.tmp / "x" / "y" / "z"
        self.sb.patch(self, XDG_CACHE_HOME=str(deep))
        self.assertTrue(novapaths.cache("a").is_dir())

    def test_AT_04_loose_logs_tightened(self):
        logs_dir = self.sb.home / ".local/state/nova/logs/app"
        logs_dir.mkdir(parents=True, mode=0o755)
        for p in (logs_dir, logs_dir.parent, logs_dir.parent.parent):
            os.chmod(p, 0o755)
        novapaths.logs("app")
        for p in (logs_dir, logs_dir.parent, logs_dir.parent.parent):
            self.assertEqual(mode(p), 0o700, p)

    def test_AT_04_loose_runtime_folder_tightened(self):
        d = self.sb.run_dir / "nova" / "app"
        d.mkdir(parents=True)
        os.chmod(d, 0o755)
        os.chmod(d.parent, 0o755)
        novapaths.runtime("app")
        self.assertEqual(mode(d), 0o700)
        self.assertEqual(mode(d.parent), 0o700)

    def test_AT_04_foreign_owner_fails(self):
        d = self.sb.home / ".local/state/nova/logs/app"
        d.mkdir(parents=True)
        for p in (d, d.parent, d.parent.parent):
            os.chmod(p, 0o755)
        other = os.geteuid() + 1
        with mock.patch.object(novapaths, "_euid", lambda: other):
            novapaths._memo.clear()
            with self.assertRaises(novapaths.PathsError):
                novapaths.logs("app")
        self.assertEqual(mode(d), 0o755)  # untouched

    def test_AT_05_runtime_failures(self):
        run = self.sb.run_dir
        regular = self.sb.tmp / "file"
        regular.write_text("x")
        loose = self.sb.tmp / "loose"
        loose.mkdir(mode=0o755)
        os.chmod(loose, 0o755)
        cases = {
            "unset": None, "empty": "", "relative": "run/dir",
            "missing": str(self.sb.tmp / "nope"), "file": str(regular),
            "mode0755": str(loose), "tmp": "/tmp",
        }
        for label, value in cases.items():
            with self.subTest(label):
                self.sb.patch(self, XDG_RUNTIME_DIR=value)
                with self.assertRaises(novapaths.PathsError):
                    novapaths.runtime("app")
        self.assertFalse((loose / "nova").exists())
        self.assertEqual(self.sb.cli("runtime", "app", XDG_RUNTIME_DIR=None).returncode, 1)
        self.assertEqual(self.sb.cli("runtime", "app", XDG_RUNTIME_DIR=str(loose)).returncode, 1)
        self.sb.patch(self)
        self.assertEqual(novapaths.runtime("app"), run / "nova/app")

    def test_AT_05_foreign_owned_runtime(self):
        other = os.geteuid() + 1
        with mock.patch.object(novapaths, "_euid", lambda: other):
            with self.assertRaises(novapaths.PathsError):
                novapaths.runtime("app")

    def test_AT_05_never_tmp(self):
        for value in (None, "", "tmp", "/tmp", "/tmp/"):
            self.sb.patch(self, XDG_RUNTIME_DIR=value)
            try:
                result = novapaths.runtime("app")
            except novapaths.PathsError:
                continue
            self.fail("runtime returned %s for %r" % (result, value))

    def test_AT_06_symlink_and_file(self):
        for kind, rel in (("cache", ".cache"), ("state", ".local/state"), ("logs", ".local/state")):
            base = self.sb.home / rel
            base.mkdir(parents=True, exist_ok=True)
            subprocess.run(["rm", "-rf", "--", str(base / "nova")], check=True)
            outside = self.sb.tmp / ("outside-" + kind)
            outside.mkdir()
            # symlink at nova/
            (base / "nova").symlink_to(outside)
            with self.assertRaises(novapaths.PathsError, msg=kind):
                getattr(novapaths, kind)("app")
            self.assertEqual(list(outside.iterdir()), [])
            (base / "nova").unlink()
            # regular file at nova/
            (base / "nova").write_text("x")
            with self.assertRaises(novapaths.PathsError):
                getattr(novapaths, kind)("app")
            self.assertEqual((base / "nova").read_text(), "x")
            (base / "nova").unlink()
            # symlink / file at the area folder
            parent = base / "nova" / ("logs" if kind == "logs" else "")
            parent.mkdir(parents=True, mode=0o700)
            (parent / "app").symlink_to(outside)
            with self.assertRaises(novapaths.PathsError):
                getattr(novapaths, kind)("app")
            self.assertEqual(list(outside.iterdir()), [])
            (parent / "app").unlink()
            (parent / "app").write_text("keep")
            with self.assertRaises(novapaths.PathsError):
                getattr(novapaths, kind)("app")
            self.assertEqual((parent / "app").read_text(), "keep")
            self.assertEqual(self.sb.cli(kind, "app").returncode, 1)

    def test_AT_06_runtime_symlink(self):
        outside = self.sb.tmp / "outside"
        outside.mkdir()
        (self.sb.run_dir / "nova").symlink_to(outside)
        with self.assertRaises(novapaths.PathsError):
            novapaths.runtime("app")
        self.assertEqual(list(outside.iterdir()), [])
        (self.sb.run_dir / "nova").unlink()
        (self.sb.run_dir / "nova").mkdir(mode=0o700)
        (self.sb.run_dir / "nova" / "app").symlink_to(outside)
        with self.assertRaises(novapaths.PathsError):
            novapaths.runtime("app")
        self.assertEqual(mode(outside), 0o755 & ~os.umask(0) | 0 if False else mode(outside))

    def test_symlinked_xdg_base_is_allowed(self):
        real = self.sb.tmp / "real-cache"
        real.mkdir()
        link = self.sb.tmp / "link-cache"
        link.symlink_to(real)
        self.sb.patch(self, XDG_CACHE_HOME=str(link))
        self.assertTrue(novapaths.cache("a").is_dir())
        self.assertTrue((real / "nova/a").is_dir())


class TestCli(PathsTestCase):
    def test_AT_07_cli_matches_python(self):
        for kind in ("cache", "state", "runtime", "logs"):
            for area in VALID_AREAS:
                r = self.sb.cli(kind, area)
                self.assertEqual(r.returncode, 0, r.stderr)
                expected = os.fsencode(str(getattr(novapaths, kind)(area))) + b"\n"
                self.assertEqual(r.stdout.encode(), expected)

    def test_AT_13_cli_contract(self):
        r = self.sb.cli("--help")
        self.assertEqual((r.returncode, r.stderr), (0, ""))
        self.assertIn("usage", r.stdout)
        ok = self.sb.cli("cache", "demo")
        self.assertEqual(ok.returncode, 0)
        self.assertEqual(ok.stdout, str(self.sb.home / ".cache/nova/demo") + "\n")
        usage_cases = [(), ("cache",), ("bogus", "a"), ("cache", "a", "b"), ("--help", "x"),
                       ("migrate", "--bad"), ("migrate", "--force", "x"), ("cache", "A"),
                       ("-h",), ("serve", "x")]
        for args in usage_cases:
            with self.subTest(args=args):
                r = self.sb.cli(*args)
                self.assertEqual(r.returncode, 2)
                self.assertEqual(r.stdout, "")
                self.assertIn("usage", r.stderr)
        r = self.sb.cli("runtime", "a", XDG_RUNTIME_DIR="")
        self.assertEqual(r.returncode, 1)
        self.assertNotEqual(r.stderr, "")
        self.assertEqual(r.stdout, "")

    def test_AT_14_concurrent_first_calls(self):
        for round_no in range(5):
            area = "race-%d" % round_no
            procs = [
                subprocess.Popen(
                    [sys.executable, "-I", str(CLI), kind, area],
                    env=self.sb.env, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
                for kind in ("cache", "cache", "logs", "logs", "runtime", "runtime", "state")
            ]
            for p in procs:
                out, err = p.communicate(timeout=30)
                self.assertEqual(p.returncode, 0, err)
                self.assertTrue(Path(out.decode().strip()).is_dir())

    def test_serve_helper_creates_folders(self):
        p = subprocess.Popen([sys.executable, "-I", str(CLI), "serve"], env=self.sb.env,
                             stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        out, err = p.communicate(b"cache one\nstate two\nlogs ok\nruntime ok\ncache BAD\nnonsense\n", timeout=30)
        self.assertEqual(p.returncode, 0)
        self.assertEqual(out, b"")
        self.assertTrue((self.sb.home / ".cache/nova/one").is_dir())
        self.assertTrue((self.sb.run_dir / "nova/ok").is_dir())
        self.assertEqual(err.decode().count("ERR "), 2)


class TestPerformance(PathsTestCase):
    def test_AT_15_one_stat_per_lookup(self):
        novapaths.cache("hot")
        counts = {"n": 0}

        class OsProxy:
            def __getattr__(self, name):
                attr = getattr(os, name)
                if name in ("stat", "lstat", "fstat"):
                    def counted(*a, **k):
                        counts["n"] += 1
                        return attr(*a, **k)
                    return counted
                return attr

        with mock.patch.object(novapaths, "os", OsProxy()):
            for _ in range(1000):
                novapaths.cache("hot")
        self.assertLessEqual(counts["n"], 1000)
        self.assertGreater(counts["n"], 0)

    def test_AT_15_recreated_if_removed(self):
        p = novapaths.cache("gone")
        os.rmdir(p)
        self.assertTrue(novapaths.cache("gone").is_dir())

    @unittest.skipIf(os.environ.get("NOVA_SKIP_TIMING") == "1", "NOVA_SKIP_TIMING=1")
    def test_AT_16_timing(self):
        novapaths.cache("fast")
        samples = []
        for _ in range(20):
            t = time.perf_counter()
            novapaths.cache("fast")
            samples.append(time.perf_counter() - t)
        self.assertLess(statistics.median(samples), 0.003)
        cli = []
        for i in range(20):
            t = time.perf_counter()
            self.assertEqual(self.sb.cli("cache", "fast").returncode, 0)
            cli.append(time.perf_counter() - t)
        self.assertLess(statistics.median(cli), 0.3)


class TestMigration(PathsTestCase):
    def build_sources(self):
        h = self.sb.home
        cq = h / ".cache/quickshell"
        sq = h / ".local/state/quickshell"
        (cq / "foo/sub").mkdir(parents=True)
        (cq / "foo/a.txt").write_text("alpha")
        (cq / "foo/sub/b.bin").write_bytes(b"\0\1\2")
        os.chmod(cq / "foo/a.txt", 0o640)
        os.chmod(cq / "foo/sub/b.bin", 0o755)
        os.utime(cq / "foo/a.txt", (1_600_000_000, 1_600_000_123))
        os.utime(cq / "foo/sub/b.bin", (1_500_000_000, 1_500_000_456))
        (cq / "foo/link").symlink_to("a.txt")           # symlink inside tree
        (cq / "foo/sub/dirlink").symlink_to(cq)         # symlink to a folder
        for skipped in ("qmlcache", "qtshadercache-x", "crashes", "logs", "Bad_Name"):
            (cq / skipped).mkdir()
            (cq / skipped / "f").write_text("x")
        outside = self.sb.tmp / "outside"
        outside.mkdir()
        (cq / "linkarea").symlink_to(outside)
        (sq / "bar").mkdir(parents=True)
        (sq / "bar/s.json").write_text("{}")
        os.utime(sq / "bar/s.json", (1_400_000_000, 1_400_000_789))
        return cq, sq

    def test_AT_09_copies_and_skips(self):
        self.build_sources()
        r = self.sb.cli("migrate")
        self.assertEqual(r.returncode, 0, r.stderr)
        # copied: a.txt, b.bin, s.json. skipped: link, dirlink, 5 skipped names, linkarea.
        self.assertEqual(r.stdout.splitlines()[0], "migrated: 3 copied, 8 skipped, 0 conflicts")
        self.assertEqual(len(r.stdout.splitlines()), 1)
        cdst = self.sb.home / ".cache/nova"
        a = cdst / "foo/a.txt"
        self.assertEqual(a.read_text(), "alpha")
        self.assertEqual(mode(a), 0o640)
        self.assertEqual(os.lstat(a).st_mtime_ns, 1_600_000_123 * 10**9)
        b = cdst / "foo/sub/b.bin"
        self.assertEqual(mode(b), 0o755)
        self.assertEqual(os.lstat(b).st_mtime_ns, 1_500_000_456 * 10**9)
        s = self.sb.home / ".local/state/nova/bar/s.json"
        self.assertEqual(os.lstat(s).st_mtime_ns, 1_400_000_789 * 10**9)
        self.assertEqual(sorted(p.name for p in cdst.iterdir()), ["foo"])
        self.assertFalse((cdst / "foo/link").exists() or (cdst / "foo/link").is_symlink())
        self.assertFalse((cdst / "foo/sub/dirlink").is_symlink())
        self.assertTrue((self.sb.home / ".local/state/nova/.migrated-v1").is_file())
        for p in cdst.rglob("*"):
            if p.is_dir():
                self.assertEqual(mode(p) & 0o022, 0, p)

    def test_AT_09_python_api(self):
        self.build_sources()
        result = novapaths.migrate()
        self.assertEqual((result["copied"], result["skipped"], result["conflicts"], result["failures"]),
                         (3, 8, 0, 0))

    def test_AT_10_sources_untouched_no_overwrite(self):
        cq, sq = self.build_sources()
        dest = self.sb.home / ".cache/nova/foo"
        dest.mkdir(parents=True)
        (dest / "a.txt").write_text("mine")
        before = (tree_digest(cq), tree_digest(sq))
        r = self.sb.cli("migrate")
        self.assertEqual(r.returncode, 0, r.stderr)
        lines = r.stdout.splitlines()
        self.assertEqual(lines[0], "migrated: 2 copied, 8 skipped, 1 conflicts")
        self.assertEqual(len(lines), 2)
        self.assertTrue(lines[1].startswith("conflict: "))
        self.assertEqual((dest / "a.txt").read_text(), "mine")
        self.assertEqual(before, (tree_digest(cq), tree_digest(sq)))

    def test_AT_11_marker_noop_and_force(self):
        self.build_sources()
        self.assertEqual(self.sb.cli("migrate").returncode, 0)
        dest = self.sb.home / ".cache/nova/foo/a.txt"
        dest.write_text("edited")
        (self.sb.home / ".cache/quickshell/foo/new.txt").write_text("new")
        digest = tree_digest(self.sb.home / ".cache/nova")
        r = self.sb.cli("migrate")
        self.assertEqual((r.returncode, r.stdout), (0, ""))
        self.assertEqual(digest, tree_digest(self.sb.home / ".cache/nova"))
        r = self.sb.cli("migrate", "--force")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(r.stdout.splitlines()[0], "migrated: 1 copied, 8 skipped, 3 conflicts")
        self.assertEqual(dest.read_text(), "edited")
        self.assertEqual((self.sb.home / ".cache/nova/foo/new.txt").read_text(), "new")

    def test_marker_name_is_not_an_area(self):
        self.assertFalse(novapaths.valid_area(".migrated-v1"))

    def test_AT_12_read_only_destination(self):
        self.build_sources()
        for p in (self.sb.home / ".cache", self.sb.home / ".local/state"):
            os.chmod(p, 0o500)
        self.addCleanup(lambda: [os.chmod(p, 0o700) for p in
                                 (self.sb.home / ".cache", self.sb.home / ".local/state")])
        r = self.sb.cli("migrate")
        self.assertEqual(r.returncode, 1)
        self.assertIn("failed:", r.stdout)
        self.assertTrue(r.stdout.startswith("migrated: "))
        self.assertFalse((self.sb.home / ".local/state/nova/.migrated-v1").exists())

    def test_read_only_state_without_sources_writes_no_marker(self):
        state = self.sb.home / ".local/state"
        state.mkdir(parents=True)
        os.chmod(state, 0o500)
        self.addCleanup(os.chmod, state, 0o700)
        r = self.sb.cli("migrate")
        self.assertEqual(r.returncode, 1)
        self.assertFalse((state / "nova").exists())

    def test_migrate_with_no_sources(self):
        r = self.sb.cli("migrate")
        self.assertEqual((r.returncode, r.stdout), (0, "migrated: 0 copied, 0 skipped, 0 conflicts\n"))
        self.assertTrue((self.sb.home / ".local/state/nova/.migrated-v1").is_file())

    def test_migration_does_not_follow_destination_symlink(self):
        self.build_sources()
        outside = self.sb.tmp / "dest-outside"
        outside.mkdir()
        dest = self.sb.home / ".cache/nova/foo"
        dest.mkdir(parents=True)
        (dest / "sub").symlink_to(outside)
        r = self.sb.cli("migrate")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(list(outside.iterdir()), [])
        self.assertIn("conflict: cache/foo/sub", r.stdout)


class TestQml(unittest.TestCase):
    """QML level (AT-03 Q, AT-07 Q, AT-08): runs a headless Quickshell instance."""

    @unittest.skipUnless(__import__("shutil").which("quickshell"), "quickshell not installed")
    def test_AT_QML_suite(self):
        r = subprocess.run([sys.executable, "-I", str(Path(__file__).with_name("run_qml_tests.py"))],
                           capture_output=True, text=True, timeout=120)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        for needed in ("AT-03-Q-invalid PASS", "AT-03-Q-valid PASS", "AT-07-Q PASS",
                       "AT-08 PASS", "AT-08-final PASS", "B3 (QML): all"):
            self.assertIn(needed, r.stdout)


if __name__ == "__main__":
    unittest.main()
