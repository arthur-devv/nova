#!/usr/bin/env python3
"""Run the Qt Quick Test level (AT-03 Q, AT-07 Q, AT-08) in a sandboxed HOME.

Builds a scratch tree that mirrors the repository layout, registers the
singleton through a qmldir (Quickshell does this itself at run time), runs
qmltestrunner headless and finally checks that the folders exist (B3).
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
CLI = REPO / "home/.local/bin/nova-paths"
QML_SRC = REPO / "home/.config/hypr/scripts/quickshell/NovaPaths.qml"
TEST = Path(__file__).resolve().parent / "tst_novapaths.qml"
KINDS = ("cache", "state", "runtime", "logs")
AREAS = ("a", "shell-bar", "x1", "0abc", "n-2")


def main():
    runner = shutil.which("quickshell")
    if not runner:
        print("quickshell not found; QML tests skipped")
        return 0
    tmp = Path(tempfile.mkdtemp(prefix="nova-paths-qml-")).resolve()
    try:
        home = tmp / "home"
        home.mkdir()
        run = tmp / "run"
        run.mkdir(mode=0o700)
        env = {"HOME": str(home), "XDG_RUNTIME_DIR": str(run),
               "PATH": os.environ.get("PATH", "/usr/bin"),
               "QT_QPA_PLATFORM": "offscreen"}
        # Same layout as the repository, so the singleton finds ../../../../.local/bin.
        root = tmp / "repo" / "home"
        qdir = root / ".config/hypr/scripts/quickshell"
        qdir.mkdir(parents=True)
        shutil.copy(QML_SRC, qdir / "NovaPaths.qml")
        shutil.copy(TEST, qdir / "shell.qml")

        expected = {}
        for kind in KINDS:
            for area in AREAS:
                out = subprocess.run([sys.executable, "-I", str(CLI), kind, area], env=env,
                                     capture_output=True, text=True, check=True).stdout
                expected[kind + "/" + area] = out.rstrip("\n")
        # Remove them so the test proves that the QML side creates them.
        shutil.rmtree(home / ".cache", ignore_errors=True)
        shutil.rmtree(home / ".local", ignore_errors=True)
        shutil.rmtree(run / "nova", ignore_errors=True)
        (home / ".local").mkdir()
        (home / ".local/bin").symlink_to(REPO / "home/.local/bin")   # installed layout
        env["NOVA_EXPECT"] = json.dumps(expected)
        r = subprocess.run([runner, "-p", str(qdir)], env=env, text=True,
                           capture_output=True, timeout=60)
        lines = [l for l in (r.stdout + r.stderr).splitlines() if "RESULT " in l]
        print("\n".join(lines))
        sys.stderr.write(r.stdout + r.stderr) if os.environ.get("NOVA_DEBUG") else None
        if not lines or "RESULT DONE PASS" not in lines[-1] or any(" FAIL" in l for l in lines):
            sys.stderr.write(r.stdout + r.stderr)
            return 1
        missing = [p for p in expected.values() if not os.path.isdir(p)]
        if missing:
            print("B3 (QML): folders missing after QML calls:", missing)
            return 1
        print("B3 (QML): all %d folders exist after QML calls" % len(expected))
        return 0
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
