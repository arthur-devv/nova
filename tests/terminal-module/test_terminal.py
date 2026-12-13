"""CR-028 acceptance tests AT-01..AT-12 (run: python3 -I -m unittest discover tests/terminal-module)."""
import configparser, hashlib, json, os, re, shutil, stat, subprocess, tempfile, unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MOD = ROOT / "modules/terminal"
FF = MOD / "home/.config/fastfetch/config.jsonc"
BASE = MOD / "home/.config/cava/nova-base.ini"
BIN = MOD / "home/.local/bin/nova-cava"
README = MOD / "README.md"
_inbox = Path("/mission/inbox/cava-colors.ini.template")
COLORS = _inbox if _inbox.exists() else ROOT / "home/.config/matugen/templates/cava-colors.ini.template"
SYS_PATH = "/usr/bin:/bin"


def strip_jsonc(s):
    out, i, n, instr = [], 0, len(s), False
    while i < n:
        c = s[i]
        if instr:
            out.append(c)
            if c == "\\":
                out.append(s[i + 1]); i += 1
            elif c == '"':
                instr = False
        elif c == '"':
            instr = True; out.append(c)
        elif s.startswith("//", i):
            while i < n and s[i] != "\n": i += 1
            continue
        elif s.startswith("/*", i):
            i = s.index("*/", i) + 1
        else:
            out.append(c)
        i += 1
    return "".join(out)


def walk(o):
    yield o
    if isinstance(o, dict):
        for v in o.values(): yield from walk(v)
    elif isinstance(o, list):
        for v in o: yield from walk(v)


def tree_hash(p):
    h = hashlib.sha256()
    for f in sorted(Path(p).rglob("*")):
        h.update(str(f.relative_to(p)).encode())
        if f.is_file() and not f.is_symlink(): h.update(f.read_bytes())
    return h.hexdigest()


class Env:
    def __init__(self, base=True, colors=False, user=False, fake=True):
        self.t = Path(tempfile.mkdtemp())
        self.home = self.t / "home"
        self.cfg = self.home / ".config/cava"
        self.cfg.mkdir(parents=True)
        self.fakebin = self.t / "bin"; self.fakebin.mkdir()
        self.tools = self.t / "tools"; self.tools.mkdir()  # PATH without any real cava
        for n in ("bash", "cat", "mktemp", "chmod", "mv", "rm", "mkdir", "readlink", "env"):
            (self.tools / n).symlink_to(shutil.which(n, path=SYS_PATH))
        self.log = self.t / "log"
        if base: shutil.copy(BASE, self.cfg / "nova-base.ini")
        if colors: shutil.copy(COLORS, self.cfg / "colors")
        if user: (self.cfg / "user.ini").write_text("[smoothing]\nnoise_reduction = 11\n")
        if fake:
            f = self.fakebin / "cava"
            f.write_text('#!/bin/sh\nprintf "%s\\n" "$@" > "' + str(self.log) + '"\n')
            f.chmod(0o755)
        self.cache = self.home / ".cache/nova/cava"

    def run(self, *args, path=None, umask=None):
        env = {"HOME": str(self.home), "PATH": path or f"{self.fakebin}:{self.tools}"}
        cmd = ["bash", str(BIN), *args]
        if umask is not None:
            cmd = ["bash", "-c", f"umask {umask}; exec \"$@\"", "x", *cmd]
        return subprocess.run(cmd, env=env, capture_output=True, text=True)

    def done(self): shutil.rmtree(self.t, ignore_errors=True)


class T(unittest.TestCase):
    def test_AT01(self):
        d = json.loads(strip_jsonc(FF.read_text()))
        self.assertIn("$schema", d)
        types = {m if isinstance(m, str) else m["type"] for m in d["modules"]}
        need = {"os", "kernel", "cpu", "gpu", "wm", "uptime", "memory", "disk"}
        self.assertTrue(need <= types, need - types)
        self.assertFalse(types & {"command", "title", "localip", "publicip", "weather"})
        for o in walk(d):
            if isinstance(o, dict):
                for k in o:
                    self.assertNotRegex(k.lower(), r"shell$|exec|command|script")
                    self.assertNotEqual(k, "shell")

    def test_nova_logo(self):
        logo = json.loads(strip_jsonc(FF.read_text()))["logo"]
        self.assertEqual(logo["type"], "data")
        self.assertIn("$1", logo["source"]); self.assertIn("$2", logo["source"])
        self.assertEqual(set(logo["color"]), {"1", "2"})
        rows = [re.sub(r"\$\d", "", l) for l in logo["source"].split("\n")]
        self.assertLessEqual(max(map(len, rows)), 26)
        self.assertLessEqual(len(rows), 13)

    def test_labels(self):
        # every line: icon, coloured label, then the ❯ marker
        for m in json.loads(strip_jsonc(FF.read_text()))["modules"]:
            self.assertTrue(m["key"].endswith(" ❯"), m["key"])
            self.assertRegex(m["keyColor"], r"^#[0-9a-f]{6}$")

    def test_AT02(self):
        ff = shutil.which("fastfetch")
        if not ff: self.skipTest("no fastfetch")
        r = subprocess.run([ff, "--config", str(FF), "--pipe"], capture_output=True, text=True, env={"PATH": SYS_PATH, "HOME": tempfile.gettempdir()})
        self.assertEqual(r.returncode, 0, r.stderr)
        for l in r.stdout.splitlines():
            l = re.sub(r"\x1b\[[0-9;?]*[A-Za-z]", "", l)
            if len(l) > 80 and re.search(r"cpu\s*:\s*\S.{50,}", l):
                self.skipTest("host CPU name unusually long")
            self.assertLessEqual(len(l), 80)

    def test_AT03(self):
        c = configparser.ConfigParser(); c.read(BASE)
        self.assertEqual(set(c.sections()), {"general", "input", "output", "smoothing"})
        self.assertLessEqual(c.getint("general", "framerate"), 60)

    def test_AT04(self):
        e = Env(colors=True, user=True)
        try:
            r = e.run("--foo", "bar"); self.assertEqual(r.returncode, 0, r.stderr)
            eff = (e.cache / "config").read_text()
            b, c, u = BASE.read_text().strip(), COLORS.read_text().strip(), "noise_reduction = 11"
            self.assertTrue(0 <= eff.index(b) < eff.index(c) < eff.index(u))
            self.assertEqual(e.log.read_text().split(), ["-p", str(e.cache / "config"), "--foo", "bar"])
        finally: e.done()

    def test_AT05(self):
        e = Env()
        try:
            r = e.run(); self.assertEqual(r.returncode, 0, r.stderr)
            self.assertEqual((e.cache / "config").read_text().strip(), BASE.read_text().strip())
            self.assertTrue(e.log.exists())
        finally: e.done()

    def test_AT06(self):
        e = Env(base=False)
        try:
            r = e.run(); self.assertEqual(r.returncode, 1); self.assertTrue(r.stderr.strip()); self.assertFalse(e.log.exists())
        finally: e.done()
        e = Env(fake=False)
        try:
            r = e.run(path=str(e.tools)); self.assertEqual(r.returncode, 127); self.assertTrue(r.stderr.strip())
        finally: e.done()

    def test_AT07(self):
        e = Env()
        try:
            own = e.t / "own"; own.mkdir()
            (own / "cava").symlink_to(BIN)
            r = e.run(path=f"{own}:{e.fakebin}:{e.tools}")
            self.assertEqual(r.returncode, 0, r.stderr); self.assertTrue(e.log.exists())
            r = e.run(path=f"{own}:{e.tools}"); self.assertEqual(r.returncode, 127)
        finally: e.done()

    def test_AT08(self):
        e = Env(colors=True, user=True, fake=False)
        try:
            r = e.run("--print-config", path=str(e.tools))
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertIn("[color]", r.stdout); self.assertIn("noise_reduction = 11", r.stdout)
            e2 = Env()
            e2.run("--print-config"); self.assertFalse(e2.log.exists()); e2.done()
        finally: e.done()

    def test_AT09(self):
        e = Env(colors=True, user=True)
        try:
            before = tree_hash(e.home / ".config")
            r = e.run(umask="077"); self.assertEqual(r.returncode, 0, r.stderr)
            self.assertEqual(stat.S_IMODE((e.cache).stat().st_mode), 0o700)
            self.assertEqual(stat.S_IMODE((e.cache / "config").stat().st_mode), 0o644)
            self.assertEqual(before, tree_hash(e.home / ".config"))
            self.assertEqual([p.name for p in e.cache.iterdir()], ["config"])
        finally: e.done()

    def test_AT10(self):
        self.assertEqual(subprocess.run(["bash", "-n", str(BIN)]).returncode, 0)
        sc = shutil.which("shellcheck")
        if sc: self.assertEqual(subprocess.run([sc, str(BIN)]).returncode, 0)
        self.assertTrue(os.access(BIN, os.X_OK))

    def test_AT11(self):
        t = README.read_text()
        for w in ("starship", "fastfetch", "nova-cava", "user.ini"): self.assertIn(w, t)

    def test_AT12(self):
        pat = re.compile(r"/home/\w+|/Users/\w+|[\w.+-]+@(?!nova\.invalid)[\w-]+\.\w+")
        for f in [FF, BASE, BIN, README, Path(__file__)]:
            t = f.read_text()
            if f == Path(__file__): t = t.split("def test_AT12")[0]
            self.assertIsNone(pat.search(t), f)


if __name__ == "__main__": unittest.main()
