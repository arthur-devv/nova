"""Locate reference files: /mission/inbox if present, else the repository copies."""
import os

HERE = os.path.dirname(os.path.realpath(__file__))
REPO = os.path.normpath(os.path.join(HERE, "..", ".."))
QS = "home/.config/hypr/scripts/quickshell"
INBOX = "/mission/inbox"

REPO_PATHS = {
    "SettingsEditorLogic.js": QS + "/settings",
    "nova-settings-edit": "home/.local/bin",
    "novasettings.py": "home/.local/lib/nova",
    "default-settings.json": "home/.local/share/nova",
    "nova-update-check.py": "home/.config/hypr/scripts",
    "Panel.qml": QS + "/premium",
    "PanelButton.qml": QS + "/premium",
    "MenuTheme.qml": QS,
    "NovaScale.qml": QS,
    "NovaColors.qml": QS,
    "NovaThemeLogic.js": QS,
    "PanelRegistry.js": QS + "/shell",
}


def ref(name):
    inbox = os.path.join(INBOX, name)
    if os.path.isdir(INBOX) and os.path.exists(inbox):
        return inbox
    return os.path.join(REPO, REPO_PATHS[name], name)


def inbox_registry():
    """Inbox copy of PanelRegistry.js, or None when the inbox is absent."""
    p = os.path.join(INBOX, "PanelRegistry.js")
    return p if os.path.exists(p) else None


def env_for(home):
    """Environment with HOME and every XDG variable inside `home`."""
    env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": home}
    for var, sub in (("XDG_CONFIG_HOME", ".config"), ("XDG_CACHE_HOME", ".cache"),
                     ("XDG_STATE_HOME", ".local/state"), ("XDG_DATA_HOME", ".local/share")):
        env[var] = os.path.join(home, sub)
    env["XDG_RUNTIME_DIR"] = os.path.join(home, "run")
    return env
