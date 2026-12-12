"""Nova colour roles and scaling (CR-007).

Semantic colour roles with a contrast guarantee, plus one scaling model for
sizes and text.  The QML singletons NovaColors / NovaScale implement the same
algorithms (see NovaThemeLogic.js); results must be identical.

Standard library only.  All external input (files, settings) is treated as data.
"""

import json
import logging
import math
import os
import re
from pathlib import Path

log = logging.getLogger("novatheme")

MAX_FILE_BYTES = 256 * 1024
DARK_LUMINANCE = 0.18

PALETTE_KEYS = (
    "base", "mantle", "crust", "text", "subtext0", "subtext1",
    "surface0", "surface1", "surface2", "overlay0", "overlay1", "overlay2",
    "blue", "sapphire", "peach", "green", "red", "mauve", "pink",
    "yellow", "maroon", "teal",
)

# Built-in copy of the shipped aurora-theme.json (used if that file is unusable).
BUILTIN_THEME = {
    "base": "#23262e", "mantle": "#1b1e25", "crust": "#16181e",
    "text": "#eef0f6", "subtext0": "#c2c7d3", "subtext1": "#9fa6b5",
    "surface0": "#2c3039", "surface1": "#353a45", "surface2": "#454b59",
    "overlay0": "#aab0c0", "overlay1": "#c2c6d2", "overlay2": "#d6dae6",
    "blue": "#9db2e0", "sapphire": "#c9d6f5", "peach": "#d9b088",
    "green": "#7fc9a6", "red": "#e08f9b", "mauve": "#b4a0e0",
    "pink": "#c0a4c4", "yellow": "#dcb674", "maroon": "#cf8a96",
    "teal": "#84bfc4",
    "tokens": {
        "radiusControl": 10, "radiusCard": 12, "radiusPanel": 20,
        "spaceUnit": 4, "spaceSmall": 8, "spaceMedium": 16, "spaceLarge": 24,
        "typeDetail": 13, "typeBody": 15, "typeSection": 17, "typeTitle": 22,
        "iconSmall": 18, "iconNavigation": 20, "iconApplication": 32,
        "motionFast": 140, "motionPanel": 190, "motionExit": 120,
        "controlHeight": 44, "disabledOpacity": 0.6, "panelOpacity": 0.96,
        "barOpacity": 0.94, "shadowBlur": 0.65, "shadowOpacity": 0.28,
        "shadowOffset": 6, "applicationFontPoints": 10,
    },
    "contrast": {
        "base": "#0b0d11", "subtext0": "#dfe3ec", "subtext1": "#c7ccd9",
        "outline": "#828a9c",
    },
    "roles": {
        "ethernet": "green", "network": "blue", "bluetooth": "blue",
        "quiet": "mauve", "awake": "yellow", "brightness": "yellow",
        "sound": "mauve", "calendar": "peach", "notifications": "yellow",
        "appearance": "mauve", "reading": "green", "power": "red",
    },
}

# role -> palette entry (normal mode), in specification order
ROLE_SOURCES = (
    ("background", "base"), ("surface", "surface0"),
    ("surfaceRaised", "surface1"), ("surfaceSunken", "mantle"),
    ("border", "surface2"), ("focusRing", "blue"),
    ("textPrimary", "text"), ("textSecondary", "subtext0"),
    ("textMuted", "subtext1"), ("accent", "blue"),
)
STATUS_SOURCES = (
    ("success", "green"), ("warning", "yellow"),
    ("danger", "red"), ("info", "sapphire"),
)
ROLE_NAMES = (
    "background", "surface", "surfaceRaised", "surfaceSunken", "border",
    "focusRing", "textPrimary", "textSecondary", "textMuted", "accent",
    "onAccent", "success", "warning", "danger", "info", "scrim",
)
# role -> (normal minimum ratio, high-contrast minimum ratio); None = not checked
CONTRAST_RULES = {
    "textPrimary": (7.0, 7.0),
    "textSecondary": (4.5, 7.0),
    "textMuted": (3.0, 4.5),
    "border": (None, 3.0),
    "focusRing": (None, 3.0),
}
TEXT_ROLES = ("textPrimary", "textSecondary", "textMuted")

DENSITY_FACTORS = {"compact": 0.875, "comfortable": 1.0, "spacious": 1.125}
SCALE_RANGE = (0.5, 3.0)
TEXT_SCALE_RANGE = (0.8, 2.0)
MIN_FONT = 11

_HEX = re.compile(r"^#[0-9a-fA-F]{6}$")
_HEX_ANY = re.compile(r"^#(?:[0-9a-fA-F]{2})?[0-9a-fA-F]{6}$")


# ---------------------------------------------------------------- colour maths

def _round_half_up(x):
    return int(math.floor(x + 0.5))


def _rgb(colour):
    if not isinstance(colour, str) or not _HEX_ANY.match(colour):
        raise ValueError("not a colour: %r" % (colour,))
    h = colour[-6:]
    return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)


def _hex(r, g, b):
    return "#%02x%02x%02x" % (r, g, b)


def luminance(colour):
    """WCAG 2.x relative luminance."""
    def lin(v):
        v /= 255.0
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    r, g, b = _rgb(colour)
    return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)


def contrast_ratio(a, b):
    la, lb = luminance(a), luminance(b)
    hi, lo = (la, lb) if la >= lb else (lb, la)
    return (hi + 0.05) / (lo + 0.05)


def mix(a, b, t):
    """Channel-wise sRGB linear mix: t=0 gives a, t=1 gives b."""
    ca, cb = _rgb(a), _rgb(b)
    t = min(1.0, max(0.0, float(t)))
    return _hex(*[_round_half_up(x + (y - x) * t) for x, y in zip(ca, cb)])


def _mix_steps(a, b, k):
    """Exact integer version of mix(a, b, k / 20) used by the contrast search."""
    out = []
    for x, y in zip(_rgb(a), _rgb(b)):
        num = x * (20 - k) + y * k              # value * 20
        out.append((2 * num + 20) // 40)        # round half up
    return _hex(*out)


def alpha(colour, a):
    """Return '#aarrggbb' for the colour with opacity a (0..1)."""
    a = min(1.0, max(0.0, float(a)))
    r, g, b = _rgb(colour)
    return "#%02x%02x%02x%02x" % (_round_half_up(a * 255), r, g, b)


# ------------------------------------------------------------------ file input

def _read_json_file(path):
    """Return (data, problem).  Exactly one of them is None."""
    try:
        path = Path(path)
        size = path.stat().st_size
        if size > MAX_FILE_BYTES:
            return None, "file is larger than 256 KiB"
        raw = path.read_bytes()
    except OSError as exc:
        return None, "cannot read file: %s" % (exc.strerror or exc.__class__.__name__)
    return _parse_json(raw)


def _parse_json(raw):
    def refuse(name):
        raise ValueError(name)
    try:
        return json.loads(raw, parse_constant=refuse), None
    except (ValueError, RecursionError, UnicodeDecodeError):
        return None, "not valid JSON"


def palette_problems(data):
    """List the reasons why `data` cannot be used as a palette (empty = ok)."""
    if not isinstance(data, dict):
        return ["top level is not an object"]
    problems = []
    for key in PALETTE_KEYS:
        if key not in data:
            problems.append("missing palette entry: %s" % key)
        elif not isinstance(data[key], str) or not _HEX.match(data[key]):
            problems.append("palette entry %s is not #rrggbb" % key)
    return problems


def check_palette_file(path):
    """Reasons why the file would not be used as a palette override."""
    data, problem = _read_json_file(path)
    return [problem] if problem else palette_problems(data)


def _palette_only(data):
    return {k: data[k].lower() for k in PALETTE_KEYS}


def default_theme_path():
    """aurora-theme.json next to the shell, relative to the installed library."""
    return (Path(__file__).resolve().parents[3] / ".config" / "hypr" / "scripts"
            / "quickshell" / "aurora-theme.json")


def default_settings_path():
    return _xdg_dir("XDG_CONFIG_HOME", ".config") / "nova" / "settings.json"


def _xdg_dir(variable, fallback):
    """XDG rule of CONTRACTS C1: unset, empty or relative counts as unset."""
    value = os.environ.get(variable, "")
    if value and os.path.isabs(value):
        return Path(value)
    return Path(os.path.expanduser("~")) / fallback


def _default_palette_path():
    """cache("theme")/palette.json, computed read-only (novapaths would create the folder)."""
    return _xdg_dir("XDG_CACHE_HOME", ".cache") / "nova" / "theme" / "palette.json"


def load_theme(theme=None):
    """Theme dict (palette + tokens + contrast + roles); built-in on any problem."""
    if theme is None:
        theme = default_theme_path()
    if isinstance(theme, (str, os.PathLike)):
        data, problem = _read_json_file(theme)
    else:
        data, problem = theme, None
    problems = [problem] if problem else palette_problems(data)
    if problems:
        log.warning("theme file unusable (%s); using built-in values", problems[0])
        return json.loads(json.dumps(BUILTIN_THEME))
    result = _palette_only(data)
    for section in ("tokens", "contrast", "roles"):
        value = data.get(section)
        result[section] = value if isinstance(value, dict) else {}
    return result


def load_palette_override(palette=None):
    """Valid override palette (palette entries only) or None."""
    if palette is None:
        palette = _default_palette_path()
    if isinstance(palette, (str, os.PathLike)):
        if not Path(palette).exists():
            return None  # no override written yet: not a problem
        data, problem = _read_json_file(palette)
        problems = [problem] if problem else palette_problems(data)
    else:
        data, problems = palette, palette_problems(palette)
    if problems:
        log.warning("override palette ignored (%s)", problems[0])
        return None
    return _palette_only(data)


# -------------------------------------------------------------------- settings

def load_settings(settings=None):
    """Settings dict (whole file); {} if missing or unusable."""
    if settings is None:
        settings = default_settings_path()
    if isinstance(settings, (str, os.PathLike)):
        data, _ = _read_json_file(settings)
    else:
        data = settings
    return data if isinstance(data, dict) else {}


def _number(value):
    ok = isinstance(value, (int, float)) and not isinstance(value, bool)
    return float(value) if ok and math.isfinite(value) else None


def _interface(settings):
    section = settings.get("interface")
    return section if isinstance(section, dict) else {}


def _interface_scale(settings):
    value = _number(_interface(settings).get("scale"))
    if value is None or not SCALE_RANGE[0] <= value <= SCALE_RANGE[1]:
        return 1.0
    return value


def _clamp_text_scale(value):
    value = _number(value)
    if value is None:
        return 1.0
    return min(TEXT_SCALE_RANGE[1], max(TEXT_SCALE_RANGE[0], value))


# ----------------------------------------------------------------- colour roles

def _passes(colour, backgrounds, minimum):
    return all(contrast_ratio(colour, bg) >= minimum for bg in backgrounds)


def _ensure_contrast(colour, backgrounds, target, minimum):
    if _passes(colour, backgrounds, minimum):
        return colour
    for step in range(1, 21):
        candidate = _mix_steps(colour, target, step)
        if _passes(candidate, backgrounds, minimum):
            return candidate
    return target


def _on_accent(accent):
    black = contrast_ratio(accent, "#000000")
    white = contrast_ratio(accent, "#ffffff")
    return "#ffffff" if white > black else "#000000"


def resolve_full(theme=None, palette=None, settings=None, high_contrast=False):
    """Roles plus details: {"roles", "adjusted", "palette", "theme", "highContrast"}."""
    theme_data = load_theme(theme)
    override = load_palette_override(palette)
    colours = override if override else _palette_only(theme_data)
    prefs = _interface(load_settings(settings))
    hc = bool(high_contrast) or prefs.get("highContrast") is True
    if hc:
        for name, value in theme_data["contrast"].items():
            if name in PALETTE_KEYS and isinstance(value, str) and _HEX.match(value):
                colours[name] = value.lower()

    roles = {name: colours[src] for name, src in ROLE_SOURCES}
    roles["onAccent"] = _on_accent(roles["accent"])
    for name, src in STATUS_SOURCES:
        roles[name] = colours[src]
    roles["scrim"] = alpha(colours["crust"], 0.6)

    backgrounds = (roles["background"], roles["surface"])
    target = "#ffffff" if luminance(roles["background"]) < DARK_LUMINANCE else "#000000"
    adjusted = []
    for name, (normal, strict) in CONTRAST_RULES.items():
        minimum = strict if hc else normal
        if minimum is None:
            continue
        fixed = _ensure_contrast(roles[name], backgrounds, target, minimum)
        if fixed != roles[name]:
            roles[name] = fixed
            adjusted.append(name)
    roles = {name: roles[name] for name in ROLE_NAMES}
    return {"roles": roles, "adjusted": adjusted, "palette": colours,
            "theme": theme_data, "highContrast": hc}


def resolve(theme=None, palette=None, settings=None, high_contrast=False):
    """Role name -> colour string."""
    return resolve_full(theme, palette, settings, high_contrast)["roles"]


def feature(name, theme=None, palette=None, settings=None, high_contrast=False):
    """Colour for a feature area (theme `roles` table), else textSecondary."""
    full = resolve_full(theme, palette, settings, high_contrast)
    entry = full["theme"]["roles"].get(name) if isinstance(name, str) else None
    if isinstance(entry, str) and entry in PALETTE_KEYS:
        return full["palette"][entry]
    return full["roles"]["textSecondary"]


# ---------------------------------------------------------------------- scaling

_TOKEN_PREFIX = {"radius": "radius", "space": "space", "icon": "icon",
                 "type": "type", "motion": "motion"}


def _token_value(tokens, kind, name):
    """Numeric token for 'control' or 'radiusControl'; None if unknown."""
    if not isinstance(name, str) or not name:
        return None
    prefix = _TOKEN_PREFIX[kind]
    candidates = [prefix + name[0].upper() + name[1:]]
    if name.startswith(prefix):
        candidates.append(name)
    for key in candidates:
        value = _number(tokens.get(key))
        if value is not None:
            return value
    return None


def scale(settings=None, text_scale=1.0, density="comfortable",
          reduced_motion=False, theme=None):
    """Scaling model: dict with `factor` and callables px/font/radius/space/icon/type/motion.

    Explicit arguments that differ from their defaults win over the values
    stored under `interface` in the settings file.
    """
    prefs = _interface(load_settings(settings))
    if _number(text_scale) is None or float(text_scale) == 1.0:
        text_scale = prefs.get("textScale", 1.0)
    if density == "comfortable" or density is None:
        density = prefs.get("density", "comfortable")
    if not reduced_motion:
        reduced_motion = prefs.get("reducedMotion") is True

    text = _clamp_text_scale(text_scale)
    factor = _interface_scale(load_settings(settings)) * DENSITY_FACTORS.get(
        density if isinstance(density, str) else "", 1.0)
    tokens = load_theme(theme)["tokens"]
    warned = set()

    def px(n):
        n = _number(n)
        if n is None:
            return 0
        value = _round_half_up(n * factor)
        return max(1, value) if n > 0 else value

    def font(n):
        n = _number(n)
        value = _round_half_up((n or 0) * factor * text)
        return max(MIN_FONT, value)

    def accessor(kind, convert):
        def get(name):
            value = _token_value(tokens, kind, name)
            if value is None:
                if repr(name) not in warned:
                    warned.add(repr(name))
                    log.warning("unknown %s token: %r", kind, name)
                return 0
            return convert(value)
        return get

    return {
        "factor": factor, "textScale": text, "reducedMotion": bool(reduced_motion),
        "px": px, "font": font,
        "radius": accessor("radius", px),
        "space": accessor("space", px),
        "icon": accessor("icon", px),
        "type": accessor("type", font),
        "motion": accessor("motion", lambda ms: 0 if reduced_motion else _round_half_up(ms)),
    }
