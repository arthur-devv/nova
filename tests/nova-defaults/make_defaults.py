#!/usr/bin/env python3
"""Regenerates default-settings.json and keybindings.md (maintainer tool).

Usage: make_defaults.py <repository-root>   (novasettings is imported from
NOVA_LIB_DIR, /mission/inbox, or <root>/home/.local/lib/nova).
"""
import copy
import json
import os
import subprocess
import sys

root = os.path.abspath(sys.argv[1])
for cand in (os.environ.get("NOVA_LIB_DIR"), "/mission/inbox",
             os.path.join(root, "home/.local/lib/nova")):
    if cand and os.path.exists(os.path.join(cand, "novasettings.py")):
        sys.path.insert(0, cand)
        break
import novasettings as ns  # noqa: E402

B = []


def bind(mods, key, action, argument="", flags=()):
    B.append({"modifiers": list(mods), "key": key, "action": action,
              "argument": argument, "flags": list(flags)})


def run(mods, key, command, flags=()):
    bind(mods, key, "exec", command, flags)


M, MS = ["MAIN"], ["MAIN", "SHIFT"]
# Apps and panels
run(M, "Return", "kitty")
run(M, "Space", "nova panel toggle applauncher")
run(M, "V", "nova panel toggle clipboard")
run(M, "comma", "nova panel toggle settings")
run(M, "N", "nova panel toggle notifications")
run(M, "A", "nova panel toggle controlcenter")
run(M, "Tab", "nova panel toggle windowoverview")
run(M, "E", "nova-files")
# Windows
bind(M, "Q", "killactive")
bind(MS, "Space", "togglefloating")
bind(M, "F", "fullscreen")
bind(M, "P", "pin")
bind(MS, "E", "exit")
for name, d in (("Left", "l"), ("Right", "r"), ("Up", "u"), ("Down", "d")):
    bind(M, name, "movefocus", d)
for name, d in (("Left", "l"), ("Right", "r"), ("Up", "u"), ("Down", "d")):
    bind(MS, name, "movewindow", d)
# Workspaces
for n in range(1, 10):
    bind(M, str(n), "workspace", str(n))
    bind(MS, str(n), "movetoworkspace", str(n))
bind(M, "bracketleft", "workspace", "e-1")
bind(M, "bracketright", "workspace", "e+1")
bind(["MAIN", "CTRL"], "S", "togglespecialworkspace", "magic")
bind(MS, "S", "movetoworkspace", "special:magic")
# Mouse
bind(M, "mouse:272", "movewindow", "", ["mouse"])
bind(M, "mouse:273", "resizewindow", "", ["mouse"])
# Session
run(M, "L", "nova-lock")
run([], "Print", "nova-screenshot")
run(M, "S", "nova-screenshot region")
# Media
run([], "XF86AudioRaiseVolume", "nova-status volume sink up 5", ["locked", "repeat"])
run([], "XF86AudioLowerVolume", "nova-status volume sink down 5", ["locked", "repeat"])
run([], "XF86AudioMute", "nova-status mute sink toggle", ["locked"])
run([], "XF86AudioMicMute", "nova-status mute source toggle", ["locked"])
run([], "XF86MonBrightnessUp", "brightnessctl set 5%+", ["locked", "repeat"])
run([], "XF86MonBrightnessDown", "brightnessctl set 5%-", ["locked", "repeat"])
run([], "XF86AudioPlay", "playerctl play-pause", ["locked"])
run([], "XF86AudioPause", "playerctl play-pause", ["locked"])
run([], "XF86AudioNext", "playerctl next", ["locked"])
run([], "XF86AudioPrev", "playerctl previous", ["locked"])

doc = copy.deepcopy(ns.DEFAULTS)
doc["keybindings"]["list"] = B
doc["startup"] = [{"command": c, "shell": False} for c in (
    "systemctl --user start nova-status.service nova-settings-watch.service",
    "awww-daemon", "nova-wallpaper restore", "nova-shell", "hypridle", "swayosd-server", "nova-clipboard-watch",
    "nova-guide startup")]
errs = [d for d in ns.validate(doc) if d["level"] == "error"]
if errs:
    sys.exit(f"invalid: {errs}")
out = os.path.join(root, "home/.local/share/nova/default-settings.json")
with open(out, "w", encoding="utf-8") as fh:
    fh.write(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")
table = subprocess.run([os.path.join(root, "home/.local/bin/nova-default-settings"), "table"],
                       capture_output=True, text=True, check=True,
                       env={**os.environ, "NOVA_LIB_DIR": os.path.dirname(ns.__file__)}).stdout
with open(os.path.join(root, "home/.local/share/nova/keybindings.md"), "w", encoding="utf-8") as fh:
    fh.write(table)
