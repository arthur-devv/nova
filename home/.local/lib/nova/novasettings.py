"""Nova settings v2: schema validation, loading, saving and v1 migration.

Standard library only. Nothing in a settings file is ever executed, and
diagnostic messages never contain setting values.
"""

import copy
import json
import math
import os
import re
import stat
import sys

MAX_FILE_BYTES = 1024 * 1024
LAST_GOOD_AREA = "settings"

DEFAULTS = {
    "version": 2,
    "general": {"workspaceCount": 5, "showGuideAtStartup": True, "showHelpButton": True},
    "interface": {"scale": 1.0},
    "wallpaper": {"folder": "~/Pictures/Wallpapers"},
    "keyboard": {"layouts": ["us"], "options": []},
    "updates": {"source": "", "channel": "stable"},
    "keybindings": {"mainModifier": "SUPER", "list": []},
    "startup": [],
    "monitors": [],
    "migrations": {},
}

WALLPAPER_RESTORE_COMMAND = "nova-wallpaper restore"

# Read-only consumers (nova-guide) set this to False so load() never writes;
# the migration then applies to the returned settings in memory only.
persist_startup_migration = True

MAIN_MODIFIERS = ("SUPER", "ALT", "CTRL")
BIND_MODIFIERS = ("MAIN", "SUPER", "ALT", "CTRL", "SHIFT")
BIND_FLAGS = {"e": "repeat", "l": "locked", "r": "release", "m": "mouse", "n": "nonConsuming"}
FLAG_NAMES = tuple(BIND_FLAGS.values())
CHANNELS = ("stable", "testing")

LAYOUT_RE = re.compile(r"[a-z]{2,8}(\([a-z0-9_-]+\))?", re.ASCII)
OPTION_RE = re.compile(r"[a-z0-9_]+:[a-z0-9_]+", re.ASCII)
ACTION_RE = re.compile(r"[a-z][a-z0-9_]*", re.ASCII)

MAX_BINDINGS, MAX_STARTUP, MAX_MONITORS = 500, 100, 16


class SettingsError(Exception):
    """Raised by save() when settings are invalid or cannot be written."""

    def __init__(self, message, diagnostics=None):
        super().__init__(message)
        self.diagnostics = diagnostics or []


# --------------------------------------------------------------- diagnostics

def _diag(level, pointer, message):
    return {"level": level, "pointer": pointer, "message": message}


def _escape(token):
    return str(token).replace("~", "~0").replace("/", "~1")


def has_errors(diagnostics):
    return any(d["level"] == "error" for d in diagnostics)


# --------------------------------------------------------------- type helpers

def _is_int(v):
    return isinstance(v, int) and not isinstance(v, bool)


def _is_number(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v)


def _has_bad_chars(s, extra=""):
    return "\0" in s or any(c in s for c in extra)


# --------------------------------------------------------------- field checks
# Each check returns a list of (pointer suffix, message) problems.

def _c_int(lo, hi):
    def check(v):
        if _is_int(v) and lo <= v <= hi:
            return []
        return [("", f"must be a whole number from {lo} to {hi}")]
    return check


def _c_num(lo, hi):
    def check(v):
        if _is_number(v) and lo <= v <= hi:
            return []
        return [("", f"must be a number from {lo} to {hi}")]
    return check


def _c_bool(v):
    return [] if isinstance(v, bool) else [("", "must be true or false")]


def _c_enum(options):
    def check(v):
        if isinstance(v, str) and v in options:
            return []
        return [("", "must be one of: " + ", ".join(options))]
    return check


def _c_string(v):
    return [] if isinstance(v, str) else [("", "must be a string")]


def _c_folder(v):
    if not isinstance(v, str):
        return [("", "must be a string")]
    if "\0" in v:
        return [("", "must not contain a NUL character")]
    if not (v.startswith("/") or v.startswith("~/")):
        return [("", "must be an absolute path or start with ~/")]
    return []


def _c_string_list(item_re, what, min_items, max_items):
    def check(v):
        if not isinstance(v, list):
            return [("", "must be a list")]
        problems = []
        if not min_items <= len(v) <= max_items:
            problems.append(("", f"must have {min_items} to {max_items} items"))
        for i, item in enumerate(v):
            if not isinstance(item, str) or not item_re.fullmatch(item):
                problems.append((f"/{i}", f"is not a valid {what}"))
        return problems
    return check


SECTIONS = {
    "general": {
        "workspaceCount": _c_int(1, 20),
        "showGuideAtStartup": _c_bool,
        "showHelpButton": _c_bool,
    },
    "interface": {"scale": _c_num(0.5, 3.0)},
    "wallpaper": {"folder": _c_folder},
    "keyboard": {
        "layouts": _c_string_list(LAYOUT_RE, "XKB layout name", 1, 8),
        "options": _c_string_list(OPTION_RE, "XKB option", 0, 1 << 30),
    },
    "updates": {"source": _c_string, "channel": _c_enum(CHANNELS)},
}

KNOWN_TOP = {"version", "keybindings", "startup", "monitors", "legacy", "migrations"} | set(SECTIONS)


def _warn_unknown(diags, pointer, obj, known):
    for key in obj:
        if key not in known:
            diags.append(_diag("warning", f"{pointer}/{_escape(key)}", "unknown key (kept as is)"))


def _expect_object(diags, pointer, value):
    if isinstance(value, dict):
        return True
    diags.append(_diag("error", pointer, "must be an object"))
    return False


def _expect_list(diags, pointer, value, max_items):
    if not isinstance(value, list):
        diags.append(_diag("error", pointer, "must be a list"))
        return False
    if len(value) > max_items:
        diags.append(_diag("error", pointer, f"must have at most {max_items} items"))
    return True


# --------------------------------------------------------------- entry checks

def _check_fields(diags, pointer, obj, rules):
    for key, check in rules.items():
        if key in obj:
            for suffix, msg in check(obj[key]):
                diags.append(_diag("error", f"{pointer}/{key}{suffix}", msg))


def _c_modifiers(v):
    if not isinstance(v, list):
        return [("", "must be a list")]
    problems, seen = [], set()
    for i, m in enumerate(v):
        if not isinstance(m, str) or m not in BIND_MODIFIERS:
            problems.append((f"/{i}", "must be one of: " + ", ".join(BIND_MODIFIERS)))
        elif m in seen:
            problems.append((f"/{i}", "is listed twice"))
        else:
            seen.add(m)
    return problems


def _c_flags(v):
    if not isinstance(v, list):
        return [("", "must be a list")]
    problems, seen = [], set()
    for i, f in enumerate(v):
        if not isinstance(f, str) or f not in FLAG_NAMES:
            problems.append((f"/{i}", "must be one of: " + ", ".join(FLAG_NAMES)))
        elif f in seen:
            problems.append((f"/{i}", "is listed twice"))
        else:
            seen.add(f)
    return problems


def _c_key(v):
    if not isinstance(v, str) or not v:
        return [("", "must be a non-empty string")]
    if len(v) > 64:
        return [("", "must be at most 64 characters")]
    if any(c.isspace() for c in v):
        return [("", "must not contain whitespace")]
    return []


def _c_action(v):
    if isinstance(v, str) and ACTION_RE.fullmatch(v):
        return []
    return [("", "must be a dispatcher name such as exec or workspace")]


def _c_argument(v):
    if not isinstance(v, str):
        return [("", "must be a string")]
    if len(v) > 1024:
        return [("", "must be at most 1024 characters")]
    if _has_bad_chars(v, "\n"):
        return [("", "must not contain a newline or NUL character")]
    return []


def _c_command(v):
    if not isinstance(v, str) or not v:
        return [("", "must be a non-empty string")]
    if len(v) > 4096:
        return [("", "must be at most 4096 characters")]
    if _has_bad_chars(v, "\n"):
        return [("", "must not contain a newline or NUL character")]
    return []


BINDING_RULES = {"modifiers": _c_modifiers, "key": _c_key, "action": _c_action,
                 "argument": _c_argument, "flags": _c_flags}
BINDING_REQUIRED = ("modifiers", "key", "action")
STARTUP_RULES = {"command": _c_command, "shell": _c_bool}


def _binding_identity(entry, main_modifier):
    """Modifier set and key that identify a binding (MAIN resolved)."""
    mods = frozenset(main_modifier if m == "MAIN" else m for m in entry["modifiers"])
    return mods, entry["key"]


def _validate_bindings(diags, obj):
    section = obj["keybindings"]
    if not _expect_object(diags, "/keybindings", section):
        return
    _warn_unknown(diags, "/keybindings", section, {"mainModifier", "list"})
    main = section.get("mainModifier", "SUPER")
    if "mainModifier" in section:
        for _, msg in _c_enum(MAIN_MODIFIERS)(main):
            diags.append(_diag("error", "/keybindings/mainModifier", msg))
    if main not in MAIN_MODIFIERS:
        main = "SUPER"
    if "list" not in section:
        return
    pointer = "/keybindings/list"
    items = section["list"]
    if not _expect_list(diags, pointer, items, MAX_BINDINGS):
        return
    seen = {}
    for i, entry in enumerate(items):
        ptr = f"{pointer}/{i}"
        if not _expect_object(diags, ptr, entry):
            continue
        _warn_unknown(diags, ptr, entry, set(BINDING_RULES))
        for req in BINDING_REQUIRED:
            if req not in entry:
                diags.append(_diag("error", f"{ptr}/{req}", "is required"))
        before = len(diags)
        _check_fields(diags, ptr, entry, BINDING_RULES)
        if len(diags) == before and all(r in entry for r in BINDING_REQUIRED):
            ident = _binding_identity(entry, main)
            if ident in seen:
                diags.append(_diag("error", ptr, f"duplicates the binding at index {seen[ident]}"))
            else:
                seen[ident] = i


def _validate_startup(diags, obj):
    if not _expect_list(diags, "/startup", obj["startup"], MAX_STARTUP):
        return
    for i, entry in enumerate(obj["startup"]):
        ptr = f"/startup/{i}"
        if not _expect_object(diags, ptr, entry):
            continue
        _warn_unknown(diags, ptr, entry, set(STARTUP_RULES))
        if "command" not in entry:
            diags.append(_diag("error", f"{ptr}/command", "is required"))
        _check_fields(diags, ptr, entry, STARTUP_RULES)


def _c_mode(v):
    if v == "preferred":
        return []
    if not isinstance(v, dict):
        return [("", 'must be "preferred" or an object with width, height and refresh')]
    problems = []
    for key in ("width", "height", "refresh"):
        if key not in v:
            problems.append((f"/{key}", "is required"))
    for key in ("width", "height"):
        if key in v:
            problems += [(f"/{key}{s}", m) for s, m in _c_int(1, 16384)(v[key])]
    if "refresh" in v:
        problems += [(f"/refresh{s}", m) for s, m in _c_num(1, 1000)(v["refresh"])]
    return problems


def _c_position(v):
    if v == "auto":
        return []
    if not isinstance(v, dict):
        return [("", 'must be "auto" or an object with x and y')]
    problems = []
    for key in ("x", "y"):
        if key not in v:
            problems.append((f"/{key}", "is required"))
        elif not _is_int(v[key]):
            problems.append((f"/{key}", "must be a whole number"))
    return problems


def _c_match(v):
    if not isinstance(v, dict):
        return [("", "must be an object with either name or description")]
    present = [k for k in ("name", "description") if k in v]
    if len(present) != 1:
        return [("", "must contain exactly one of name or description")]
    value = v[present[0]]
    if not isinstance(value, str) or not value:
        return [(f"/{present[0]}", "must be a non-empty string")]
    return []


MONITOR_RULES = {
    "match": _c_match, "mode": _c_mode, "position": _c_position,
    "scale": _c_num(0.25, 4), "transform": _c_int(0, 7), "enabled": _c_bool,
}


def _validate_monitors(diags, obj):
    if not _expect_list(diags, "/monitors", obj["monitors"], MAX_MONITORS):
        return
    for i, entry in enumerate(obj["monitors"]):
        ptr = f"/monitors/{i}"
        if not _expect_object(diags, ptr, entry):
            continue
        _warn_unknown(diags, ptr, entry, set(MONITOR_RULES))
        if "match" not in entry:
            diags.append(_diag("error", f"{ptr}/match", "is required"))
        _check_fields(diags, ptr, entry, MONITOR_RULES)


def validate(obj):
    """Return all diagnostics for a settings object (missing keys are fine)."""
    diags = []
    if not _expect_object(diags, "", obj):
        return diags
    _warn_unknown(diags, "", obj, KNOWN_TOP)
    if "version" in obj and not (_is_int(obj["version"]) and obj["version"] == 2):
        diags.append(_diag("error", "/version", "must be the whole number 2"))
    for name, rules in SECTIONS.items():
        if name not in obj:
            continue
        ptr = f"/{name}"
        if _expect_object(diags, ptr, obj[name]):
            _warn_unknown(diags, ptr, obj[name], set(rules))
            _check_fields(diags, ptr, obj[name], rules)
    if "keybindings" in obj:
        _validate_bindings(diags, obj)
    if "startup" in obj:
        _validate_startup(diags, obj)
    if "monitors" in obj:
        _validate_monitors(diags, obj)
    if "legacy" in obj:
        _expect_object(diags, "/legacy", obj["legacy"])
    if "migrations" in obj:
        if _expect_object(diags, "/migrations", obj["migrations"]):
            for key, value in obj["migrations"].items():
                if not isinstance(value, bool):
                    diags.append(_diag("error", f"/migrations/{_escape(key)}", "must be true or false"))
    return diags


# --------------------------------------------------------------- paths / IO

def _home():
    return os.path.expanduser("~")


def _xdg_dir(var, fallback):
    value = os.environ.get(var, "")
    return value if value and os.path.isabs(value) else fallback


def default_path():
    return os.path.join(_xdg_dir("XDG_CONFIG_HOME", os.path.join(_home(), ".config")),
                        "nova", "settings.json")


def v1_default_path():
    return os.path.join(_home(), ".config", "hypr", "settings.json")


class _Missing(Exception):
    pass


class _Unreadable(Exception):
    pass


def _read_limited(path):
    """Read a regular file of at most 1 MiB; raise _Missing or _Unreadable."""
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC)
    except FileNotFoundError:
        raise _Missing()
    except PermissionError:
        raise _Unreadable("the file cannot be read (permission denied)")
    except OSError:
        raise _Unreadable("the file cannot be opened")
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            raise _Unreadable("the path is not a regular file")
        if st.st_size > MAX_FILE_BYTES:
            raise _Unreadable("the file is larger than 1 MiB")
        with os.fdopen(fd, "rb", closefd=False) as fh:
            data = fh.read(MAX_FILE_BYTES + 1)
    except OSError:
        raise _Unreadable("the file cannot be read")
    finally:
        os.close(fd)
    if len(data) > MAX_FILE_BYTES:
        raise _Unreadable("the file is larger than 1 MiB")
    return data


def _reject_constant(name):
    raise ValueError("non-finite numbers are not allowed")


def _parse(data):
    """Parse bytes into an object; return (obj, error_message_or_None)."""
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError:
        return None, "the file is not valid UTF-8"
    try:
        return json.loads(text, parse_constant=_reject_constant), None
    except json.JSONDecodeError as exc:
        return None, f"invalid JSON at line {exc.lineno}, column {exc.colno}"
    except (ValueError, RecursionError):
        return None, "invalid JSON (unsupported number or nesting too deep)"


def _atomic_write(path, text):
    """Write text to path atomically with mode 0600; refuse symlink targets."""
    path = os.fspath(path)
    if os.path.islink(path):
        raise SettingsError("refusing to write through a symbolic link")
    folder = os.path.dirname(path) or "."
    os.makedirs(folder, mode=0o700, exist_ok=True)
    tmp = os.path.join(folder, f".{os.path.basename(path)}.{os.getpid()}.{os.urandom(4).hex()}.tmp")
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_CLOEXEC | os.O_NOFOLLOW, 0o600)
    try:
        with os.fdopen(fd, "wb") as fh:
            fh.write(text if isinstance(text, bytes) else text.encode("utf-8"))
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise
    try:
        dfd = os.open(folder, os.O_RDONLY | os.O_DIRECTORY)
        try:
            os.fsync(dfd)
        finally:
            os.close(dfd)
    except OSError:
        pass


# --------------------------------------------------------------- merge defaults

def _fill(user, defaults):
    """User keys first (in their order), then missing defaults."""
    out = {}
    for key, value in user.items():
        if isinstance(value, dict) and isinstance(defaults.get(key), dict):
            out[key] = _fill(value, defaults[key])
        else:
            out[key] = copy.deepcopy(value)
    for key, value in defaults.items():
        if key not in out:
            out[key] = copy.deepcopy(value)
    return out


_BINDING_DEFAULTS = {"argument": "", "flags": []}
_STARTUP_DEFAULTS = {"shell": False}
_MONITOR_DEFAULTS = {"mode": "preferred", "position": "auto", "scale": 1,
                     "transform": 0, "enabled": True}


def _with_defaults(obj):
    """Complete a validated settings object with defaults (entries too)."""
    out = _fill(obj, DEFAULTS)
    out["keybindings"]["list"] = [_fill(e, _BINDING_DEFAULTS) for e in out["keybindings"]["list"]]
    out["startup"] = [_fill(e, _STARTUP_DEFAULTS) for e in out["startup"]]
    out["monitors"] = [_fill(e, _MONITOR_DEFAULTS) for e in out["monitors"]]
    return out


def _defaults():
    return copy.deepcopy(DEFAULTS)


# --------------------------------------------------------------- start-up migration

def _apply_startup_migration(settings):
    """Add 'nova-wallpaper restore' once, after nova-shell; record it so a
    user's later removal is respected. Returns True when something changed."""
    migrations = settings.get("migrations")
    if not isinstance(migrations, dict) or migrations.get("wallpaperRestore"):
        return False
    startup = settings.get("startup")
    if not isinstance(startup, list):
        return False
    commands = [e.get("command") for e in startup if isinstance(e, dict)]
    if WALLPAPER_RESTORE_COMMAND in commands:
        migrations["wallpaperRestore"] = True
        return True
    entry = {"command": WALLPAPER_RESTORE_COMMAND, "shell": False}
    if "nova-shell" in commands:
        startup.insert(commands.index("nova-shell") + 1, entry)
    else:
        startup.append(entry)
    migrations["wallpaperRestore"] = True
    return True


# --------------------------------------------------------------- load

def _read_settings(path):
    """Read and validate one file. Returns (settings|None, diagnostics).

    Raises _Missing when the file does not exist.
    """
    try:
        data = _read_limited(path)
    except _Unreadable as exc:
        return None, [_diag("error", "", str(exc)[0].upper() + str(exc)[1:])], None
    obj, problem = _parse(data)
    if problem:
        return None, [_diag("error", "", problem[0].upper() + problem[1:])], None
    diags = validate(obj)
    if has_errors(diags):
        return None, diags, None
    return _with_defaults(obj), diags, data


def _last_good_path():
    try:
        import novapaths
        return os.path.join(os.fspath(novapaths.state(LAST_GOOD_AREA)), "last-good.json")
    except Exception:
        return None


def _store_last_good(data):
    path = _last_good_path()
    if path is None:
        return
    try:
        with open(path, "rb") as fh:
            if fh.read(MAX_FILE_BYTES + 1) == data and not os.path.islink(path):
                return
    except OSError:
        pass
    try:
        _atomic_write(path, data)
    except (OSError, SettingsError):
        pass  # last-good is a convenience; never fail a load because of it


def _load_last_good():
    path = _last_good_path()
    if path is None:
        return None
    try:
        settings, _, _ = _read_settings(path)
    except _Missing:
        return None
    return settings


def load(path=None):
    """Return (settings, diagnostics). Never raises for user mistakes."""
    path = os.fspath(path) if path is not None else default_path()
    migration_diags = []
    for attempt in range(2):
        try:
            settings, diags, data = _read_settings(path)
        except _Missing:
            v1 = v1_default_path()
            if attempt == 0 and os.path.lexists(v1):
                migrated, migration_diags = migrate(v1_path=v1, v2_path=path)
                if has_errors(migration_diags) and not os.path.lexists(path):
                    return migrated, migration_diags
                continue
            return _defaults(), migration_diags
        break
    else:  # pragma: no cover - second pass cannot miss unless removed concurrently
        return _defaults(), migration_diags
    if settings is not None:
        _store_last_good(data)
        if _apply_startup_migration(settings) and persist_startup_migration:
            try:
                save(settings, path)
            except (SettingsError, OSError) as exc:
                diags.append(_diag("warning", "", f"could not record the start-up migration: {exc}"))
        return settings, migration_diags + diags
    fallback = _load_last_good()
    if fallback is not None:
        note = "using the last good settings instead"
        return fallback, migration_diags + diags + [_diag("warning", "", note)]
    return _defaults(), migration_diags + diags + [_diag("warning", "", "using default settings instead")]


def check_file(path):
    """Validate a file without side effects. Returns diagnostics."""
    try:
        _, diags, _ = _read_settings(os.fspath(path))
    except _Missing:
        return [_diag("warning", "", "the file does not exist; defaults apply")]
    return diags


# --------------------------------------------------------------- save

def save(settings, path=None):
    """Validate and atomically write settings. Raises SettingsError if invalid."""
    diags = validate(settings)
    if has_errors(diags):
        errors = [d for d in diags if d["level"] == "error"]
        raise SettingsError(f"settings are invalid ({len(errors)} error(s)); nothing written", errors)
    path = os.fspath(path) if path is not None else default_path()
    doc = dict(settings)
    if "version" not in doc:
        doc = {"version": 2, **doc}
    _atomic_write(path, json.dumps(doc, indent=2, ensure_ascii=False) + "\n")


# --------------------------------------------------------------- migration

_MOD_WORDS = {"SUPER": "SUPER", "ALT": "ALT", "CTRL": "CTRL", "SHIFT": "SHIFT",
              "CONTROL": "CTRL", "MOD4": "SUPER", "WIN": "SUPER", "LOGO": "SUPER"}
_SIDE_RE = re.compile(r"(.+)_[LR]")
_TYPE_RE = re.compile(r"bind([elrmn]*)")


def _convert_modifier(word):
    word = word.upper()
    if word == "$MAINMOD":
        return "MAIN"
    if word in _MOD_WORDS:
        return _MOD_WORDS[word]
    side = _SIDE_RE.fullmatch(word)
    if side and side.group(1) in _MOD_WORDS:
        return _MOD_WORDS[side.group(1)]
    return None


def _convert_binding(entry):
    """Return (binding, None) or (None, reason)."""
    if not isinstance(entry, dict):
        return None, "not an object"
    kind = _TYPE_RE.fullmatch(entry.get("type", "bind")) if isinstance(entry.get("type", "bind"), str) else None
    if not kind:
        return None, "unknown bind type"
    mods_raw = entry.get("mods", "")
    if not isinstance(mods_raw, str):
        return None, "modifiers are not a string"
    mods = []
    for word in re.split(r"[\s+]+", mods_raw):
        if not word:
            continue
        mod = _convert_modifier(word)
        if mod is None:
            return None, "unknown modifier word"
        if mod not in mods:
            mods.append(mod)
    flags = []
    for letter in kind.group(1):
        if BIND_FLAGS[letter] not in flags:
            flags.append(BIND_FLAGS[letter])
    binding = {"modifiers": mods, "key": entry.get("key"),
               "action": entry.get("dispatcher"), "argument": entry.get("command", ""),
               "flags": flags}
    for name, check in (("key", _c_key), ("action", _c_action), ("argument", _c_argument)):
        if check(binding[name]):
            return None, f"invalid {name}"
    return binding, None


def _convert_monitor(entry, index, warn):
    if not isinstance(entry, dict):
        return None, "not an object"
    description, name = entry.get("description"), entry.get("name")
    if isinstance(description, str) and description:
        match = {"description": description}
    elif isinstance(name, str) and name:
        match = {"name": name}
    else:
        return None, "no monitor name or description"
    ptr = f"/monitors/{index}"
    mon = {"match": match, "mode": "preferred", "position": "auto",
           "scale": 1, "transform": 0, "enabled": True}
    res = [entry.get(k) for k in ("resW", "resH", "rate")]
    if any(_is_number(v) and v != 0 for v in res):
        w, h, r = res
        if all(_is_number(v) for v in res) and _is_int(w) and _is_int(h) \
                and not _c_int(1, 16384)(w) and not _c_int(1, 16384)(h) and not _c_num(1, 1000)(r):
            mon["mode"] = {"width": w, "height": h, "refresh": r}
        else:
            warn(ptr, "v1 monitor resolution is incomplete or out of range; using the preferred mode")
    x, y = entry.get("x"), entry.get("y")
    if x is not None or y is not None:
        if _is_int(x) and _is_int(y):
            mon["position"] = {"x": x, "y": y}
        else:
            warn(ptr, "v1 monitor position is not a pair of whole numbers; using automatic position")
    if "scale" in entry:
        if _c_num(0.25, 4)(entry["scale"]):
            warn(ptr, "v1 monitor scale is not a number from 0.25 to 4; using 1")
        else:
            mon["scale"] = entry["scale"]
    if "transform" in entry:
        if _c_int(0, 7)(entry["transform"]):
            warn(ptr, "v1 monitor transform is not a whole number from 0 to 7; using 0")
        else:
            mon["transform"] = entry["transform"]
    return mon, None


def _convert_startup(entry):
    command = entry.get("command") if isinstance(entry, dict) else entry
    if _c_command(command):
        return None, "invalid command"
    return {"command": command, "shell": True}, None


def _home_relative(folder):
    home = _home().rstrip("/")
    if folder == "~":
        return "~/"
    if folder.startswith("~/"):
        return folder
    if home and (folder == home or folder.startswith(home + "/")):
        return "~/" + folder[len(home):].lstrip("/")
    return folder


def _split_list(value):
    return [part.strip() for part in value.split(",") if part.strip()]


def _convert_v1(v1):
    """Convert a v1 object into (settings, diagnostics)."""
    diags = []

    def warn(pointer, message):
        diags.append(_diag("warning", pointer, message))

    out = _defaults()
    rest = dict(v1)

    def pop(key):
        present = key in rest
        return rest.pop(key, None), present

    scale, present = pop("uiScale")
    if present:
        if _is_number(scale):
            clamped = min(3.0, max(0.5, scale))
            if clamped != scale:
                warn("/interface/scale", "v1 uiScale was outside 0.5 to 3.0 and was clamped")
            out["interface"]["scale"] = clamped
        else:
            warn("/interface/scale", "v1 uiScale is not a number; using the default")

    for v1key, section, key in (("openGuideAtStartup", "general", "showGuideAtStartup"),
                                ("topbarHelpIcon", "general", "showHelpButton")):
        value, present = pop(v1key)
        if present:
            if isinstance(value, bool):
                out[section][key] = value
            else:
                warn(f"/{section}/{key}", f"v1 {v1key} is not true or false; using the default")

    count, present = pop("workspaceCount")
    if present:
        if _c_int(1, 20)(count):
            warn("/general/workspaceCount", "v1 workspaceCount is not a whole number from 1 to 20; using the default")
        else:
            out["general"]["workspaceCount"] = count

    folder, present = pop("wallpaperDir")
    if present:
        if not isinstance(folder, str) or _c_folder(_home_relative(folder)):
            warn("/wallpaper/folder", "v1 wallpaperDir is not an absolute path; using the default")
        else:
            out["wallpaper"]["folder"] = _home_relative(folder)

    for v1key, key, rule, what, low, high in (
            ("language", "layouts", LAYOUT_RE, "layout", 1, 8),
            ("kbOptions", "options", OPTION_RE, "option", 0, 1 << 30)):
        value, present = pop(v1key)
        if not present:
            continue
        if not isinstance(value, str):
            warn(f"/keyboard/{key}", f"v1 {v1key} is not a string; using the default")
            continue
        items, kept = _split_list(value), []
        for item in items:
            if not rule.fullmatch(item):
                warn(f"/keyboard/{key}", f"a v1 {v1key} {what} entry is not valid and was dropped")
            elif item not in kept:
                kept.append(item)
        if len(kept) > high:
            warn(f"/keyboard/{key}", f"v1 {v1key} has too many entries; extra ones were dropped")
            kept = kept[:high]
        if len(kept) < low:
            warn(f"/keyboard/{key}", f"v1 {v1key} has no usable entries; using the default")
        else:
            out["keyboard"][key] = kept

    source, present = pop("updateSource")
    if present:
        if isinstance(source, str):
            out["updates"]["source"] = source
        else:
            warn("/updates/source", "v1 updateSource is not a string; using the default")
    channel, present = pop("updateChannel")
    if present:
        if isinstance(channel, str) and channel in CHANNELS:
            out["updates"]["channel"] = channel
        else:
            warn("/updates/channel", "v1 updateChannel is not stable or testing; using stable")

    def convert_list(v1key, convert, extra=()):
        items, present = pop(v1key)
        results = []
        if not present:
            return results
        if not isinstance(items, list):
            warn(f"/{v1key}", f"v1 {v1key} is not a list; skipped")
            return results
        for i, item in enumerate(items):
            result, reason = convert(item, i) if extra else convert(item)
            if result is None:
                warn(f"/{v1key}/{i}", f"v1 {v1key}[{i}] skipped: {reason}")
            else:
                results.append(result)
        return results

    monitors = convert_list("monitors", lambda e, i: _convert_monitor(e, i, warn), extra=(1,))
    if len(monitors) > MAX_MONITORS:
        warn("/monitors", f"more than {MAX_MONITORS} monitors; extra ones were dropped")
        monitors = monitors[:MAX_MONITORS]
    out["monitors"] = monitors

    # Bindings: later duplicates replace earlier ones.
    bindings = {}
    raw_bindings, present = pop("keybinds")
    if present and not isinstance(raw_bindings, list):
        warn("/keybinds", "v1 keybinds is not a list; skipped")
        raw_bindings = []
    for i, entry in enumerate(raw_bindings or []):
        binding, reason = _convert_binding(entry)
        if binding is None:
            warn(f"/keybinds/{i}", f"v1 keybinds[{i}] skipped: {reason}")
            continue
        ident = _binding_identity(binding, "SUPER")
        if ident in bindings:
            warn(f"/keybinds/{i}", f"v1 keybinds[{i}] replaces an earlier binding with the same keys")
            del bindings[ident]
        bindings[ident] = binding
    listed = list(bindings.values())
    if len(listed) > MAX_BINDINGS:
        warn("/keybinds", f"more than {MAX_BINDINGS} key bindings; extra ones were dropped")
        listed = listed[:MAX_BINDINGS]
    out["keybindings"]["list"] = listed

    startup = convert_list("startup", _convert_startup)
    if len(startup) > MAX_STARTUP:
        warn("/startup", f"more than {MAX_STARTUP} start-up commands; extra ones were dropped")
        startup = startup[:MAX_STARTUP]
    out["startup"] = startup

    if rest:
        out["legacy"] = {}
        for key, value in rest.items():
            out["legacy"][key] = value
            warn(f"/legacy/{_escape(key)}", f"v1 key '{key}' has no v2 equivalent and was kept under legacy")
    return out, diags


def migrate(v1_path=None, v2_path=None, dry_run=False):
    """Convert the v1 file into a v2 file. Returns (settings, diagnostics)."""
    v1_path = os.fspath(v1_path) if v1_path is not None else v1_default_path()
    v2_path = os.fspath(v2_path) if v2_path is not None else default_path()
    if os.path.lexists(v2_path):
        try:
            existing, _, _ = _read_settings(v2_path)
        except _Missing:
            existing = None
        return (existing or _defaults()), [_diag("warning", "", "the v2 settings file already exists; nothing to migrate")]
    try:
        data = _read_limited(v1_path)
    except _Missing:
        return _defaults(), [_diag("error", "", "there is no v1 settings file to migrate")]
    except _Unreadable as exc:
        return _defaults(), [_diag("error", "", f"v1 settings: {exc}")]
    v1, problem = _parse(data)
    if problem:
        return _defaults(), [_diag("error", "", f"v1 settings: {problem}")]
    if not isinstance(v1, dict):
        return _defaults(), [_diag("error", "", "v1 settings must be a JSON object")]
    settings, diags = _convert_v1(v1)
    _apply_startup_migration(settings)
    problems = [d for d in validate(settings) if d["level"] == "error"]
    if problems:  # defensive: a conversion bug must not write a bad file
        return _defaults(), diags + problems
    if not dry_run:
        try:
            save(settings, v2_path)
        except (SettingsError, OSError) as exc:
            diags.append(_diag("error", "", f"could not write the v2 settings file: {exc}"))
    return settings, diags
