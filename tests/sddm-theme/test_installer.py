"""AT-11 .. AT-15 (U level). Only temporary roots; real system paths untouched."""
import os, shutil, stat, subprocess, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
SCRIPT = os.path.join(REPO, "system", "sddm", "install-sddm-theme.sh")
THEME = os.path.join(REPO, "system", "sddm", "nova")


BASH = shutil.which("bash")


def run(args, root=None, env_extra=None, path=None):
    env = {"PATH": path or os.environ["PATH"], "LC_ALL": "C"}
    if root is not None:
        env["NOVA_SDDM_ROOT"] = root
    env.update(env_extra or {})
    return subprocess.run([BASH, SCRIPT] + args, env=env, capture_output=True, text=True)


def _read(p):
    with open(p, "rb") as f:
        return f.read()


def snapshot(root):
    out = {}
    for d, dirs, files in os.walk(root):
        for n in dirs + files:
            p = os.path.join(d, n)
            st = os.lstat(p)
            out[os.path.relpath(p, root)] = (stat.S_IMODE(st.st_mode),
                                              _read(p) if os.path.isfile(p) else None)
    return out


class Installer(unittest.TestCase):
    def setUp(self):
        self._t = tempfile.TemporaryDirectory()
        self.root = os.path.realpath(self._t.name)

    def tearDown(self):
        self._t.cleanup()

    def theme_files(self):
        out = []
        for d, _, files in os.walk(THEME):
            out += [os.path.relpath(os.path.join(d, f), THEME) for f in files]
        return sorted(out)

    def test_AT11_dry_run_and_apply(self):
        r = run(["install"], self.root)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(os.listdir(self.root), [])
        for f in self.theme_files():
            self.assertIn(f, r.stdout)
        self.assertIn("50-nova-theme.conf", r.stdout)
        r = run(["install", "--apply"], self.root)
        self.assertEqual(r.returncode, 0, r.stderr)
        dest = os.path.join(self.root, "usr/share/sddm/themes/nova")
        self.assertEqual(stat.S_IMODE(os.stat(dest).st_mode), 0o755)
        for f in self.theme_files():
            p = os.path.join(dest, f)
            self.assertEqual(stat.S_IMODE(os.stat(p).st_mode), 0o644, f)
            self.assertEqual(_read(p), _read(os.path.join(THEME, f)))
        dp = os.path.join(self.root, "etc/sddm.conf.d/50-nova-theme.conf")
        txt = _read(dp).decode()
        self.assertIn("[Theme]", txt)
        self.assertIn("Current=nova", txt)
        self.assertIn("Nova", txt)
        self.assertIn("uninstall", txt)
        self.assertEqual(stat.S_IMODE(os.stat(dp).st_mode), 0o644)
        self.assertEqual(os.listdir(os.path.dirname(dp)), ["50-nova-theme.conf"])
        before = snapshot(self.root)
        r = run(["install", "--apply"], self.root)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(snapshot(self.root), before)

    def test_AT12_root_rules(self):
        if os.geteuid() == 0:
            self.skipTest("needs a non-root user")
        r = run(["install", "--apply"])
        self.assertEqual(r.returncode, 1)
        self.assertIn("Run with sudo to install the login theme: sudo ", r.stderr)
        self.assertIn("install --apply", r.stderr)
        for bad in ("relative/path", "/tmp/../etc", "/tmp/x/..", ".."):
            r = run(["install"], bad)
            self.assertEqual(r.returncode, 2, bad)
        with open(SCRIPT, encoding="utf-8") as f:
            for line in f:
                s = line.strip()
                if "sudo" not in s:
                    continue
                self.assertTrue(s.startswith("echo ") and '"' in s, "sudo outside message: " + s)

    def test_AT13_other_current(self):
        d = os.path.join(self.root, "etc/sddm.conf.d")
        os.makedirs(d)
        other = os.path.join(d, "10-other.conf")
        with open(other, "w") as f:
            f.write("[Theme]\nCurrent=other\n")
        main = os.path.join(self.root, "etc/sddm.conf")
        with open(main, "w") as f:
            f.write("[Theme]\nCurrent=maya\n")
        a, b = _read(other), _read(main)
        r = run(["install", "--apply"], self.root)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("name order", r.stdout)
        self.assertIn("later values win", r.stdout)
        self.assertIn("10-other.conf", r.stdout)
        self.assertEqual(_read(other), a)
        self.assertEqual(_read(main), b)

    def test_AT14_uninstall(self):
        run(["install", "--apply"], self.root)
        other_theme = os.path.join(self.root, "usr/share/sddm/themes/other")
        os.makedirs(other_theme)
        with open(os.path.join(other_theme, "Main.qml"), "w") as f:
            f.write("x")
        other_drop = os.path.join(self.root, "etc/sddm.conf.d/10-other.conf")
        with open(other_drop, "w") as f:
            f.write("[Theme]\nCurrent=other\n")
        before = snapshot(self.root)
        r = run(["uninstall"], self.root)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(snapshot(self.root), before)
        r = run(["uninstall", "--apply"], self.root)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertFalse(os.path.exists(os.path.join(self.root, "usr/share/sddm/themes/nova")))
        self.assertFalse(os.path.exists(os.path.join(self.root, "etc/sddm.conf.d/50-nova-theme.conf")))
        self.assertTrue(os.path.exists(os.path.join(other_theme, "Main.qml")))
        self.assertTrue(os.path.exists(other_drop))
        self.assertEqual(run(["uninstall", "--apply"], self.root).returncode, 0)

    def test_AT15_preview_and_usage(self):
        bindir = os.path.join(self.root, "bin")
        os.makedirs(bindir)
        log = os.path.join(self.root, "args.txt")
        g = os.path.join(bindir, "sddm-greeter-qt6")
        with open(g, "w") as f:
            f.write('#!/bin/sh\nprintf "%s\\n" "$@" > "$GREETER_LOG"\n')
        os.chmod(g, 0o755)
        base = "/usr/bin:/bin"
        r = run(["preview"], path=bindir + ":" + base, env_extra={"GREETER_LOG": log})
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(_read(log).decode().split("\n")[:3], ["--test-mode", "--theme", THEME])
        empty = os.path.join(self.root, "empty")
        os.makedirs(empty)
        os.symlink(shutil.which("dirname"), os.path.join(empty, "dirname"))
        r = run(["preview"], path=empty)
        self.assertEqual(r.returncode, 127)
        self.assertTrue(r.stderr.strip())
        for args in ([], ["bogus"], ["install", "--force"], ["preview", "x"], ["uninstall", "x"]):
            self.assertEqual(run(args, path=base).returncode, 2, args)


if __name__ == "__main__":
    unittest.main()
