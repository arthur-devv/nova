#!/usr/bin/env python3
"""Build a throw-away shell tree and run the Qt Quick tests headless.

Reference files (CR-007 singletons, Panel, Nova's existing search scripts) come
from /mission/inbox, or from the repository copies when the inbox is absent.
Usage: run_qml_tests.py [tst_file ...]
"""
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
SHELL = REPO / "home/.config/hypr/scripts/quickshell"
INBOX = Path("/mission/inbox")

REFERENCE = {  # file name -> (inbox name, repository path inside the shell folder)
    "AuroraCatalog.js": "",
    "NovaScale.qml": "", "NovaColors.qml": "", "NovaThemeLogic.js": "",
    "DesktopNavigation.qml": "", "premium/Panel.qml": "premium/Panel.qml",
    "applauncher/LauncherSearch.js": "applauncher/LauncherSearch.js",
    "settings/SettingsSearch.js": "settings/SettingsSearch.js",
}


def reference(rel):
    inbox = INBOX / Path(rel).name
    if inbox.exists():
        return inbox
    repo = SHELL / rel
    if repo.exists():
        return repo
    raise SystemExit(f"reference file not found: {rel}")


def build(tree):
    shell = Path(tree) / "shell"
    for rel in REFERENCE:
        dest = shell / rel
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(reference(rel), dest)
    for stub in (HERE / "stubs").iterdir():
        dest = shell / ("applauncher" if stub.name in ("AppIndex.qml", "WindowIndex.qml") else "") / stub.name
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(stub, dest)
    for name in ("Launcher.qml", "LauncherRows.js"):
        shutil.copy(SHELL / "applauncher" / name, shell / "applauncher" / name)
    for d in (shell, shell / "applauncher", shell / "premium"):
        lines = []
        for f in sorted(d.glob("*.qml")):
            text = f.read_text()
            lines.append(("singleton " if "pragma Singleton" in text else "") + f"{f.stem} 1.0 {f.name}")
        (d / "qmldir").write_text("\n".join(lines) + "\n")
    tst = shell / "tst"
    tst.mkdir()
    for f in HERE.glob("tst_*.qml"):
        shutil.copy(f, tst / f.name)
    return tst


def main(names):
    runner = "/usr/lib/qt6/bin/qmltestrunner"
    with tempfile.TemporaryDirectory() as tree, tempfile.TemporaryDirectory() as home:
        tst = build(tree)
        env = dict(os.environ, QT_QPA_PLATFORM="offscreen", HOME=home, XDG_CONFIG_HOME=home + "/c",
                   XDG_CACHE_HOME=home + "/k", XDG_RUNTIME_DIR=home)
        env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
        inputs = [str(tst / n) for n in names] or [str(tst)]
        cmd = [runner, "-import", str(HERE / "qmlstubs"), "-import", str(Path(tree) / "shell"), "-o", "-,txt"]
        for i in inputs:
            cmd += ["-input", i]
        proc = subprocess.run(cmd, env=env, capture_output=True, text=True, timeout=240)
        sys.stdout.write(proc.stdout)
        sys.stderr.write(proc.stderr)
        return proc.returncode


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
