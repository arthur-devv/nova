"""Test stand-in for Nova Paths (C1), runtime kind only. Not shipped."""
import os
import stat
from pathlib import Path
import re


class PathsError(Exception):
    pass


def runtime(area):
    if not isinstance(area, str) or not re.fullmatch(r"[a-z0-9][a-z0-9-]{0,63}", area) or area == "logs":
        raise ValueError("bad area")
    base = os.environ.get("XDG_RUNTIME_DIR", "")
    if not base or not os.path.isabs(base):
        raise PathsError("XDG_RUNTIME_DIR is not usable")
    st = os.stat(base)
    if st.st_uid != os.getuid() or stat.S_IMODE(st.st_mode) != 0o700:
        raise PathsError("XDG_RUNTIME_DIR must be owned by the user with mode 0700")
    path = Path(base) / "nova" / area
    path.mkdir(parents=True, exist_ok=True)
    os.chmod(path.parent, 0o700)
    os.chmod(path, 0o700)
    return path
