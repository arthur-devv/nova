#!/usr/bin/env python3
"""Nova installer — copy-based, dry run by default. Run it through ./install.sh.

How it works
  1. Build the complete result in a private staging directory: repository layers
     (core, selected modules, profile overlay), preferences, Nova's settings file
     (settings v2) and every generated file (nova-base, nova-settings compile,
     theme files). Generators run only inside the stage, in a clean environment
     whose HOME and XDG folders all point into the stage, so they can never
     touch a running session or the real home.
  2. Compare the stage with the target home and print the plan:
       NEW     file will be created
       UPDATE  file will be replaced (the current version is backed up first)
       SAME    already identical, nothing to do
       KEEP    machine or preference file that exists and is deliberately kept
  3. With --apply, carry out exactly that plan. Backups go to
     <target>/.local/state/nova/install-backups/<timestamp>/.

The installer never installs packages, never runs sudo, never enables services
and never reloads Hyprland or Quickshell; it prints those steps instead.
Standard library only.
"""
import argparse
import datetime
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
MODULES = ["files", "terminal"]
PREFERENCE_FILES = ["desktop-menu.json", "aurora-profiles.json", "aurora-appearance.json"]
HYPR = ".config/hypr"

SETTINGS_REL = ".config/nova/settings.json"        # settings v2 (CR-002)
V1_SETTINGS_REL = f"{HYPR}/settings.json"          # older Nova; migrated, never removed
# Files every install must end up with (relative to the home directory).
REQUIRED = [
    SETTINGS_REL, f"{HYPR}/nova/base.lua", f"{HYPR}/nova/settings.lua", f"{HYPR}/hypridle.conf",
    ".config/swayosd/style.css", ".cache/matugen/colors-gtk.css",
    ".config/kitty/kitty-matugen-colors.conf", ".config/nvim/matugen_colors.lua",
]
# Files nova-base may own (marker on the first line) or leave to the user. The
# target's copies are seeded into the stage so nova-base itself decides.
BASE_FILES = [f"{HYPR}/nova/base.lua", f"{HYPR}/hypridle.conf", ".config/gtk-3.0/settings.ini",
              ".config/gtk-4.0/settings.ini", ".config/qt5ct/qt5ct.conf", ".config/kitty/kitty.conf"]
# Stage paths that are working state of the generators, never installed.
STAGE_ONLY = (".nova-install-bin", ".nova-build", ".local/state/", ".cache/settings_watcher")
# matugen's templates hold fixed colours (no placeholders), so its output is
# the template itself; matugen is not needed at install time.
MATUGEN = {
    ".config/kitty/kitty-matugen-colors.conf": "kitty-colors.conf.template",
    ".config/nvim/matugen_colors.lua": "nvim-colors.lua.template",
    ".config/cava/colors": "cava-colors.ini.template",
}
# Machine-local display identities (created by install.sh, never committed).
# "main" is the PC screen the shell prefers; "secondary" is where it moves when
# the main monitor switches to a console input. Find serials with: hyprctl monitors
DISPLAYS_STUB = {"main": "", "secondary": ""}
SERVICES = {
    "core": ["nova-status.service", "nova-settings-watch.service", "nova-character.service",
             "nova-health.timer", "maintain.timer (optional weekly housekeeping)"],
    "files": ["files-recents.path", "files-sidebar.timer"],
}


class Plan:
    def __init__(self):
        self.entries = {}      # rel -> (action, category)
        self.warnings = []
        self.errors = []

    def add(self, rel, action, category):
        self.entries[rel] = (action, category)


def is_text(data):
    return b"\0" not in data[:8192]


def read_json(path, fallback=None):
    try:
        return json.loads(Path(path).read_text())
    except (OSError, ValueError):
        return fallback


def write_json(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")


def repository_files():
    """Files Git would commit (tracked plus untracked-but-not-ignored).

    The installer installs exactly these, so ignored artefacts in a working copy,
    such as caches or build output, can never reach a home directory."""
    try:
        r = subprocess.run(["git", "-C", str(REPO), "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
                           capture_output=True, check=True)
        return {REPO / f for f in r.stdout.decode().split("\0") if f}
    except (OSError, subprocess.CalledProcessError):
        return None   # not a Git checkout (e.g. a release tarball): use every file


ALLOWED = None


def copy_layer(src_root, stage, target, sources):
    """Copy one layer into the stage, rendering @HOME@ for the target."""
    for src in sorted(src_root.rglob("*")):
        if src.is_dir() and not src.is_symlink():
            continue
        if ALLOWED is not None and src not in ALLOWED:
            continue
        rel = str(src.relative_to(src_root))
        dst = stage / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        if dst.exists() or dst.is_symlink():
            dst.unlink()
        if src.is_symlink():
            os.symlink(os.readlink(src), dst)
        else:
            data = src.read_bytes()
            if is_text(data) and b"@HOME@" in data:
                data = data.replace(b"@HOME@", str(target).encode())
            dst.write_bytes(data)
            shutil.copymode(src, dst)
        sources[rel] = src_root


def merged(default, overrides):
    result = dict(default)
    result.update(overrides or {})
    return result


def check_dependencies(layers, plan):
    rows = []
    for line in (REPO / "packages/dependencies.tsv").read_text().splitlines():
        if not line.strip() or line.startswith("#"):
            continue
        layer, package, check, purpose = line.split("\t")
        if layer not in layers:
            continue
        found = Path(check).exists() if check.startswith("/") else shutil.which(check) is not None
        rows.append((layer, package, check, purpose, found))
        if not found:
            msg = f"missing {package} ({purpose})"
            (plan.warnings if layer in ("optional", "build") else plan.errors).append(msg)
    return rows


def run(cmd, env, what, plan, quiet=False):
    r = subprocess.run(cmd, env=env, capture_output=True, text=True, timeout=300)
    if r.returncode != 0 and not quiet:
        plan.errors.append(f"{what} failed: {(r.stderr or r.stdout).strip()[-400:]}")
    return r


def stage_env(stage):
    """A clean environment for generators: everything points into the stage."""
    stub = stage / ".nova-install-bin"
    stub.mkdir(exist_ok=True)
    # Defence in depth: any hyprctl call from a generator hits this no-op.
    (stub / "hyprctl").write_text("#!/bin/sh\nexit 0\n")
    (stub / "hyprctl").chmod(0o755)
    return {"PATH": f"{stub}:{stage}/.local/bin:/usr/local/bin:/usr/bin:/bin", "LANG": "C.UTF-8",
            "HOME": str(stage), "XDG_CONFIG_HOME": str(stage / ".config"),
            "XDG_CACHE_HOME": str(stage / ".cache"), "XDG_STATE_HOME": str(stage / ".local/state"),
            "XDG_DATA_HOME": str(stage / ".local/share"), "XDG_RUNTIME_DIR": str(stage / ".nova-install-bin"),
            "NOVA_NO_RELOAD": "1", "AURORA_THEME_NO_RELOAD": "1", "PYTHONDONTWRITEBYTECODE": "1", "NOVA_LIB_DIR": str(stage / ".local/lib/nova")}


def prepare_settings(stage, target, plan, outputs, kept):
    """Nova's settings file (v2): keep the user's, migrate an older one, or start from defaults."""
    env = stage_env(stage)
    bin_ = stage / ".local/bin"
    if (target / SETTINGS_REL).exists():
        (stage / SETTINGS_REL).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(target / SETTINGS_REL, stage / SETTINGS_REL)
        kept[SETTINGS_REL] = "settings"
        r = run([sys.executable, "-I", str(bin_ / "nova-settings"), "check"], env, "settings check", plan, quiet=True)
        if r.returncode != 0:
            plan.warnings.append(f"{SETTINGS_REL} has problems; Nova will fall back as documented "
                                 f"(run: nova-settings check)")
        return
    if (target / V1_SETTINGS_REL).exists():
        (stage / V1_SETTINGS_REL).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(target / V1_SETTINGS_REL, stage / V1_SETTINGS_REL)
        run([sys.executable, "-I", str(bin_ / "nova-settings"), "migrate"], env,
            "settings migration (nova-settings migrate)", plan)
        outputs[SETTINGS_REL] = "settings (migrated from v1)"
    else:
        run([sys.executable, "-I", str(bin_ / "nova-default-settings"), "install"], env,
            "default settings (nova-default-settings install)", plan)
        outputs[SETTINGS_REL] = "settings (defaults)"


def generate(stage, target, modules, plan):
    """Run Nova's own generators inside the stage, never against a live session."""
    templates = stage / ".config/matugen/templates"
    for out, tpl in MATUGEN.items():
        if out.startswith(".config/cava/") and "terminal" not in modules:
            continue
        (stage / out).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(templates / tpl, stage / out)

    env = stage_env(stage)
    # Seed nova-base's files from the target so user-owned files stay untouched.
    for rel in BASE_FILES:
        if (target / rel).is_file() and not (stage / rel).exists():
            (stage / rel).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(target / rel, stage / rel)
    bin_ = stage / ".local/bin"
    r = run([sys.executable, "-I", str(bin_ / "nova-base")], env, "base configuration (nova-base)", plan)
    for line in (r.stdout or "").splitlines():
        if "user-owned" in line:
            plan.warnings.append("nova-base kept a user-owned file: "
                                 + line.strip().replace(str(stage) + "/", "~/").replace("user-owned ", ""))
    scripts = stage / HYPR / "scripts"
    run([sys.executable, "-I", "-c",
         "import sys; sys.path.insert(0, sys.argv[1]); from pathlib import Path; "
         "from aurora_theme import sync; sync(Path(sys.argv[2]), Path(sys.argv[3]))",
         str(scripts), str(stage / HYPR), str(stage)], env, "theme generation (aurora_theme.py)", plan)
    run([sys.executable, "-I", str(bin_ / "nova-settings"), "compile"], env,
        "settings compilation (nova-settings compile)", plan)
    shutil.rmtree(stage / ".nova-install-bin", ignore_errors=True)

    # Generators wrote stage paths; point them at the real target.
    s, t = str(stage).encode(), str(target).encode()
    for p in stage.rglob("*"):
        if p.is_file() and not p.is_symlink():
            data = p.read_bytes()
            if s in data and is_text(data):
                p.write_bytes(data.replace(s, t))


LUA_STUB = (
    "local function any() return setmetatable({}, {__index=function() return any() end,"
    " __call=function() return any() end}) end "
    "NOVA_BINDS = 0 "
    "hl = setmetatable({bind=function() NOVA_BINDS = NOVA_BINDS + 1 end},"
    " {__index=function() return any() end})"
)


def verify(stage, target, plan):
    """Static checks on the staged result: Lua syntax, a stub load of the entry
    file, and the programs named by key bindings and start-up entries."""
    hypr = stage / HYPR
    lua_files = [hypr / "hyprland.lua", hypr / "nova/base.lua", hypr / "nova/settings.lua"] + sorted(
        (hypr / "config").glob("*.lua"))
    luac = shutil.which("luac")
    if luac:
        for f in lua_files:
            if f.exists():
                r = subprocess.run([luac, "-p", str(f)], capture_output=True, text=True)
                if r.returncode != 0:
                    plan.errors.append(f"Lua syntax error in {f.relative_to(stage)}: {r.stderr.strip()[-300:]}")
    else:
        plan.warnings.append("luac not found: Lua syntax of the generated configuration not checked")
    lua = shutil.which("lua")
    if lua:
        env = {"PATH": "/usr/bin:/bin", "HOME": str(stage), "LANG": "C.UTF-8"}
        # Generated files name the target home; load them from the stage instead.
        r = subprocess.run([lua, "-e", LUA_STUB, "-e", f"dofile({json.dumps(str(hypr / 'hyprland.lua'))})",
                            "-e", "io.write('NOVA_BINDS ' .. NOVA_BINDS)"],
                           env=env, capture_output=True, text=True, timeout=60)
        binds = r.stdout.rsplit("NOVA_BINDS ", 1)[-1].strip() if "NOVA_BINDS " in r.stdout else ""
        problems = [l for l in r.stderr.splitlines() if l.startswith("nova:")]
        if r.returncode != 0 or problems or not binds.isdigit() or int(binds) == 0:
            plan.errors.append("Hyprland entry file did not load cleanly against a stub: "
                               + ("; ".join(problems) or r.stderr.strip()[-300:] or f"{binds or 'no'} key bindings"))
    else:
        plan.warnings.append("lua not found: the Hyprland entry file was not test-loaded")
    settings = read_json(stage / SETTINGS_REL, {}) or {}
    programs = set()
    for b in (settings.get("keybindings") or {}).get("list") or []:
        if isinstance(b, dict) and b.get("action") == "exec" and str(b.get("argument", "")).split():
            programs.add(str(b["argument"]).split()[0])
    for e in settings.get("startup") or []:
        if isinstance(e, dict) and not e.get("shell") and str(e.get("command", "")).split():
            programs.add(str(e["command"]).split()[0])
    for exe in sorted(programs):
        if exe.startswith("~/"):
            ok = (stage / exe[2:]).exists() or (target / exe[2:]).exists()
        elif "/" in exe:
            ok = Path(exe).exists()
        else:
            ok = (stage / ".local/bin" / exe).exists() or shutil.which(exe) is not None
        if not ok:
            plan.warnings.append(f"command used by your settings not found: {exe}")


def build_plan(stage, target, outputs, kept, plan):
    for rel in sorted(outputs):
        s, t = stage / rel, target / rel
        if not (s.exists() or s.is_symlink()):
            continue
        if t.is_symlink() or s.is_symlink():
            same = t.is_symlink() and s.is_symlink() and os.readlink(t) == os.readlink(s)
        else:
            same = t.exists() and t.read_bytes() == s.read_bytes() and (t.stat().st_mode & 0o111) == (s.stat().st_mode & 0o111)
        exists = t.exists() or t.is_symlink()
        plan.add(rel, "SAME" if same else ("UPDATE" if exists else "NEW"), outputs[rel])
    for rel, category in kept.items():
        plan.add(rel, "KEEP", category)


def apply(stage, target, plan, record):
    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    backup = target / ".local/state/nova/install-backups" / stamp
    for rel, (action, _) in plan.entries.items():
        if action not in ("NEW", "UPDATE"):
            continue
        s, t = stage / rel, target / rel
        if action == "UPDATE":
            b = backup / rel
            b.parent.mkdir(parents=True, exist_ok=True)
            if t.is_symlink():
                os.symlink(os.readlink(t), b)
            else:
                shutil.copy2(t, b)
            t.unlink()
        t.parent.mkdir(parents=True, exist_ok=True)
        if s.is_symlink():
            os.symlink(os.readlink(s), t)
        else:
            shutil.copy2(s, t)
    write_json(target / ".local/state/nova/install.json", dict(record, installedAt=stamp,
               backups=str(backup) if backup.exists() else None))
    return backup


def main():
    ap = argparse.ArgumentParser(prog="install.sh", description="Install Nova (dry run unless --apply).")
    ap.add_argument("--apply", action="store_true", help="carry out the plan (default: dry run)")
    ap.add_argument("--target", help="home directory to install into (default: $HOME)")
    ap.add_argument("--live", action="store_true", help="required with --apply when the target is your own home")
    ap.add_argument("--profile", default="none", help="personal profile from profiles/ (default: none)")
    ap.add_argument("--modules", default="", help="comma-separated: files,terminal or all")
    ap.add_argument("--build", action="store_true", help="build and install native components")
    ap.add_argument("--verbose", "-v", action="store_true", help="list every file, including SAME")
    args = ap.parse_args()

    target = Path(args.target or Path.home()).expanduser().resolve()
    live = target == Path.home().resolve()
    modules = MODULES if args.modules == "all" else [m for m in args.modules.split(",") if m]
    for m in modules:
        if m not in MODULES:
            sys.exit(f"unknown module: {m} (choose from {', '.join(MODULES)})")
    profile_dir = None
    if args.profile != "none":
        profile_dir = REPO / "profiles" / args.profile
        if not profile_dir.is_dir():
            sys.exit(f"unknown profile: {args.profile}")
    if args.apply and live and not args.live:
        sys.exit("Refusing to change your own home without --live. Run a dry run first, review it, "
                 "then add --apply --live.")
    if not target.is_dir():
        sys.exit(f"target does not exist: {target}")

    global ALLOWED
    ALLOWED = repository_files()
    plan = Plan()
    deps = check_dependencies(["core", "optional"] + modules + (["build"] if args.build else [])
                              + ([f"profile:{args.profile}"] if profile_dir else []), plan)
    stage = Path(tempfile.mkdtemp(prefix="nova-stage-"))
    try:
        sources, outputs, kept = {}, {}, {}
        layers = [REPO / "home"] + [REPO / "modules" / m / "home" for m in modules]
        if profile_dir and (profile_dir / "home").is_dir():
            layers.append(profile_dir / "home")
        for layer in layers:
            copy_layer(layer, stage, target, sources)
        for rel, root in sources.items():
            outputs[rel] = "profile" if profile_dir and root == profile_dir / "home" else (
                "module:" + root.parent.name if root.parent.parent.name == "modules" else "core")

        # Read the target's machine inputs, so generation reflects this machine.
        if (target / ".config/user-dirs.dirs").exists():
            (stage / ".config").mkdir(parents=True, exist_ok=True)
            shutil.copyfile(target / ".config/user-dirs.dirs", stage / ".config/user-dirs.dirs")

        overrides = lambda name: read_json(profile_dir / name, {}) if profile_dir else {}

        prepare_settings(stage, target, plan, outputs, kept)
        settings = read_json(stage / SETTINGS_REL, {}) or {}
        folder = str((settings.get("wallpaper") or {}).get("folder") or "~/Pictures/Wallpapers")
        wall_dir = target / folder[2:] if folder.startswith("~/") else Path(folder)

        # Preferences — created from Nova defaults plus the profile, never overwritten.
        for name in PREFERENCE_FILES:
            rel = f"{HYPR}/{name}"
            if (target / rel).exists():
                shutil.copyfile(target / rel, stage / rel)
                kept[rel] = "preference"
                continue
            data = merged(read_json(REPO / "defaults/hypr" / name, {}),
                          overrides(name.replace(".json", ".overrides.json")))
            if name == "aurora-appearance.json" and not data.get("wallpaper"):
                data["wallpaper"] = str(wall_dir / "nova-charcoal-plain-3840x2160.png")
            write_json(stage / rel, data)
            outputs[rel] = "preference"

        displays = f"{HYPR}/displays.json"
        if (target / displays).exists():
            shutil.copyfile(target / displays, stage / displays)
            kept[displays] = "machine"
        else:
            write_json(stage / displays, DISPLAYS_STUB)
            outputs[displays] = "machine (stub)"

        # Original Nova wallpapers, only inside the target, never replacing images.
        try:
            wall_rel = wall_dir.resolve().relative_to(target)
            for p in sorted((REPO / "assets/wallpapers").glob("nova-*")):
                rel = str(wall_rel / p.name)
                (stage / rel).parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(p, stage / rel)
                if (target / rel).exists() and (target / rel).read_bytes() != p.read_bytes():
                    kept[rel] = "wallpaper (differs, kept)"
                else:
                    outputs[rel] = "wallpaper"
        except ValueError:
            plan.warnings.append(f"wallpaper folder {wall_dir} is outside the target; wallpapers not copied")

        if args.build:
            out = stage / ".nova-build"
            r = run(["bash", str(REPO / "scripts/build.sh"), "--out", str(out)]
                    + ([] if "files" in modules else ["floating-bounds", "workspace-swipe", "nova-idle"]),
                    dict(os.environ), "native build (scripts/build.sh)", plan)
            if r.returncode == 0:
                built = {f"{HYPR}/config/nova-floating-bounds/nova-window-bounds-v1_1.so": "nova-window-bounds-v1_1.so",
                         f"{HYPR}/config/nova-workspace-swipe/nova-workspace-swipe-v1_4_0.so": "nova-workspace-swipe-v1_4_0.so",
                         ".local/lib/nova-character/nova-idle": "nova-idle"}
                if "files" in modules:
                    built[".local/lib/files/plugins/kf6/kio/filesrecent.so"] = "files/plugins/kf6/kio/filesrecent.so"
                    built[".local/lib/files/plugins/kf6/thumbcreator/filesmediathumbnail.so"] = \
                        "files/plugins/kf6/thumbcreator/filesmediathumbnail.so"
                for rel, src in built.items():
                    (stage / rel).parent.mkdir(parents=True, exist_ok=True)
                    shutil.copy2(out / src, stage / rel)
                    outputs[rel] = "build"
            shutil.rmtree(out, ignore_errors=True)
        else:
            plan.warnings.append("native components not built (use --build): floating-bounds and workspace-swipe plugins, "
                                 "nova-idle" + (", Files plugins" if "files" in modules else ""))

        if not plan.errors:
            generate(stage, target, modules, plan)
            for rel in REQUIRED + ([".config/cava/colors"] if "terminal" in modules else []):
                if not (stage / rel).exists():
                    plan.errors.append(f"generator did not produce {rel}")
            # Everything else the generators wrote is installed as "generated".
            for p in sorted(stage.rglob("*")):
                if p.is_dir() and not p.is_symlink():
                    continue
                rel = str(p.relative_to(stage))
                if rel in outputs or rel in kept or rel == V1_SETTINGS_REL or rel.startswith(STAGE_ONLY) \
                        or "__pycache__" in rel:
                    continue
                outputs[rel] = "generated"
            verify(stage, target, plan)

        build_plan(stage, target, outputs, kept, plan)

        # ── report ────────────────────────────────────────────────────────
        counts = {}
        for action, _ in plan.entries.values():
            counts[action] = counts.get(action, 0) + 1
        mode = "APPLY" if args.apply else "DRY RUN"
        print(f"Nova installer — {mode}")
        print(f"  repository  {REPO}")
        print(f"  target      {target}{'  (your home)' if live else ''}")
        print(f"  profile     {args.profile}   modules: {', '.join(modules) or 'none'}"
              f"   build: {'yes' if args.build else 'no'}")
        print(f"  plan        " + "  ".join(f"{k} {counts.get(k, 0)}" for k in ("NEW", "UPDATE", "SAME", "KEEP")))
        for action in ("UPDATE", "NEW", "KEEP", "SAME"):
            rows = [(rel, cat) for rel, (a, cat) in sorted(plan.entries.items()) if a == action]
            if not rows or (action == "SAME" and not args.verbose):
                continue
            if action == "NEW" and len(rows) > 40 and not args.verbose:
                by_cat = {}
                for _, cat in rows:
                    by_cat[cat] = by_cat.get(cat, 0) + 1
                print(f"\n{action} ({len(rows)}): " + ", ".join(f"{c} {n}" for c, n in sorted(by_cat.items())))
                continue
            print(f"\n{action} ({len(rows)})")
            for rel, cat in rows:
                print(f"  {rel}  [{cat}]")
        missing = [d for d in deps if not d[4]]
        print(f"\nDependencies: {len(deps) - len(missing)}/{len(deps)} present")
        for w in plan.warnings:
            print(f"  warning: {w}")
        for e in plan.errors:
            print(f"  ERROR:   {e}")

        if plan.errors:
            print("\nNothing was changed: fix the errors above first.")
            return 1
        if not args.apply:
            print("\nDry run only: nothing was changed. Add --apply to carry out this plan"
                  + (" (and --live, because the target is your home)." if live else "."))
            return 0
        version_file = REPO / "home" / HYPR / "VERSION"
        record = {"repository": str(REPO), "version": version_file.read_text().strip() if version_file.exists() else "unknown",
                  "profile": args.profile, "modules": modules}
        backup = apply(stage, target, plan, record)
        print(f"\nApplied. Backups of replaced files: {backup if backup.exists() else 'none needed'}")
        print("\nNext steps (not run automatically):")
        print("  systemctl --user daemon-reload")
        for layer in ["core"] + modules:
            for unit in SERVICES.get(layer, []):
                print(f"  systemctl --user enable --now {unit}")
        print("  log out and back in (Hyprland loads ~/.config/hypr/hyprland.lua)")
        print("  optional: Nova login screen for SDDM (needs root): see system/sddm/README.md")
        return 0
    finally:
        shutil.rmtree(stage, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
