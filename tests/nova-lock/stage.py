"""Stage a shell folder for the QML tests: the component under test plus the
CR-007 singletons from the inbox (Quickshell finds singletons by file name)."""
import pathlib
import shutil
import sys

HERE = pathlib.Path(__file__).resolve().parent
SHELL = HERE.parents[1] / "home/.config/hypr/scripts/quickshell"
INBOX = pathlib.Path("/mission/inbox")


def stage(dest):
    dest = pathlib.Path(dest)
    lock = dest / "lock"
    t = dest / "t"
    t.mkdir(parents=True)
    shutil.copytree(SHELL / "lock", lock)
    for name in ("NovaScale.qml", "NovaColors.qml", "NovaThemeLogic.js"):
        src = SHELL / name if (SHELL / name).is_file() else INBOX / name
        shutil.copy(src, dest / name)
    shutil.copy(HERE / "harness.qml", dest / "harness.qml")
    for pattern in ("tst_*.qml", "fixtures/*"):
        for f in HERE.glob(pattern):
            shutil.copy(f, t / f.name)
    (t / "pointer-ok.txt").write_text(str(t / "wall.png") + "\n")
    (t / "pointer-gone.txt").write_text(str(t / "nothing.png") + "\n")
    return dest


if __name__ == "__main__":
    stage(sys.argv[1])
