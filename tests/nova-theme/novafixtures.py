"""Fixture builders shared by the nova-theme tests (data only)."""

import json
import os
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
LIB = ROOT / "home" / ".local" / "lib" / "nova"
BIN = ROOT / "home" / ".local" / "bin" / "nova-theme"
QS_DIR = ROOT / "home" / ".config" / "hypr" / "scripts" / "quickshell"
SHIPPED_THEME = QS_DIR / "aurora-theme.json"

if str(LIB) not in sys.path:
    sys.path.insert(0, str(LIB))

PALETTE_KEYS = (
    "base", "mantle", "crust", "text", "subtext0", "subtext1",
    "surface0", "surface1", "surface2", "overlay0", "overlay1", "overlay2",
    "blue", "sapphire", "peach", "green", "red", "mauve", "pink",
    "yellow", "maroon", "teal",
)


def shipped():
    return json.loads(SHIPPED_THEME.read_text())


def dark():
    """Well-contrasted dark theme: the shipped one."""
    return shipped()


def light():
    theme = shipped()
    theme.update({
        "base": "#f4f5f8", "mantle": "#e6e8ee", "crust": "#d8dbe4",
        "text": "#14161c", "subtext0": "#2a2e38", "subtext1": "#454b59",
        "surface0": "#ffffff", "surface1": "#eceef3", "surface2": "#8a90a0",
        "blue": "#1f3f99",
    })
    theme["contrast"] = {"base": "#ffffff", "subtext0": "#000000",
                         "subtext1": "#1a1a1a", "outline": "#404040"}
    return theme


def low_contrast_dark():
    theme = shipped()
    theme.update({
        "base": "#222222", "surface0": "#2a2a2a", "text": "#555555",
        "subtext0": "#444444", "subtext1": "#333333", "surface2": "#2c2c2c",
        "blue": "#223344",
    })
    return theme


def low_contrast_light():
    theme = light()
    theme.update({
        "base": "#eeeeee", "surface0": "#e8e8e8", "text": "#aaaaaa",
        "subtext0": "#bbbbbb", "subtext1": "#cccccc", "surface2": "#e0e0e0",
    })
    return theme


FIXTURES = {
    "dark": dark, "light": light,
    "lowdark": low_contrast_dark, "lowlight": low_contrast_light,
}


def palette_of(theme):
    return {k: theme[k] for k in PALETTE_KEYS}


def write_json(path, data):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data))
    return path


def write_settings(config_home, interface):
    return write_json(Path(config_home) / "nova" / "settings.json",
                      {"interface": interface})


def clean_env(home, **extra):
    """Subprocess environment confined to `home`; nothing from the real session."""
    home = str(home)
    env = {
        "PATH": os.environ.get("PATH", "/usr/bin"),
        "HOME": home,
        "XDG_CONFIG_HOME": home + "/.config",
        "XDG_CACHE_HOME": home + "/.cache",
        "XDG_STATE_HOME": home + "/.local/state",
        "QT_QPA_PLATFORM": "offscreen",
    }
    env.update(extra)
    return env
