#!/usr/bin/env bash
# Optional installer for the Nova SDDM login theme.
#   install-sddm-theme.sh preview
#   install-sddm-theme.sh install   [--apply]
#   install-sddm-theme.sh uninstall [--apply]
# Dry run by default. Never run by Nova's main installer.
set -euo pipefail

SELF="$0"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
THEME_SRC="$SCRIPT_DIR/nova"

usage() {
    cat >&2 <<USAGE
Usage: $SELF preview
       $SELF install [--apply]
       $SELF uninstall [--apply]
Without --apply, install and uninstall only print what they would do.
USAGE
}

die_usage() {
    [ $# -eq 0 ] || echo "$*" >&2
    usage
    exit 2
}

# ---- root prefix (tests only) -------------------------------------------
ROOT=""
TEST_ROOT=0
if [ -n "${NOVA_SDDM_ROOT:-}" ]; then
    ROOT="${NOVA_SDDM_ROOT}"
    case "$ROOT" in
        /*) ;;
        *) echo "NOVA_SDDM_ROOT must be an absolute path." >&2; exit 2 ;;
    esac
    case "/$ROOT/" in
        */../*) echo "NOVA_SDDM_ROOT must not contain '..' components." >&2; exit 2 ;;
    esac
    while [ "${#ROOT}" -gt 1 ] && [ "${ROOT%/}" != "$ROOT" ]; do ROOT="${ROOT%/}"; done
    [ "$ROOT" = "/" ] && ROOT=""
    TEST_ROOT=1
fi

THEME_DEST="$ROOT/usr/share/sddm/themes/nova"
CONF_DIR="$ROOT/etc/sddm.conf.d"
DROPIN="$CONF_DIR/50-nova-theme.conf"
MAIN_CONF="$ROOT/etc/sddm.conf"
MARKER="# Installed by Nova (optional login theme)."

# ---- argument parsing ---------------------------------------------------
[ $# -ge 1 ] || die_usage
CMD="$1"
shift
APPLY=0
case "$CMD" in
    preview)
        [ $# -eq 0 ] || die_usage "preview takes no arguments."
        ;;
    install|uninstall)
        for a in "$@"; do
            case "$a" in
                --apply) APPLY=1 ;;
                *) die_usage "Unknown argument: $a" ;;
            esac
        done
        ;;
    -h|--help) usage; exit 0 ;;
    *) die_usage "Unknown command: $CMD" ;;
esac

require_root() {
    if [ "$APPLY" -eq 1 ] && [ "$TEST_ROOT" -eq 0 ] && [ "$EUID" -ne 0 ]; then
        echo "Run with sudo to install the login theme: sudo $SELF $CMD --apply" >&2
        exit 1
    fi
}

list_theme_files() {
    # NUL-separated relative paths of regular files, sorted.
    (cd -- "$THEME_SRC" && find . -type f -print0 | LC_ALL=C sort -z)
}

other_current_files() {
    # Files (other than our drop-in) that set Current=
    local f
    for f in "$MAIN_CONF" "$CONF_DIR"/*.conf; do
        [ -f "$f" ] || continue
        [ "$f" = "$DROPIN" ] && continue
        if grep -Eq '^[[:space:]]*Current[[:space:]]*=' -- "$f" 2>/dev/null; then
            printf '%s\n' "$f"
        fi
    done
}

dropin_content() {
    printf '%s\n' "$MARKER" \
        "# Remove with: install-sddm-theme.sh uninstall --apply" \
        "[Theme]" \
        "Current=nova"
}

# ---- commands -----------------------------------------------------------
do_preview() {
    if ! command -v sddm-greeter-qt6 >/dev/null 2>&1; then
        echo "sddm-greeter-qt6 not found; install SDDM with Qt 6 to preview the theme." >&2
        exit 127
    fi
    exec sddm-greeter-qt6 --test-mode --theme "$THEME_SRC"
}

do_install() {
    [ -d "$THEME_SRC" ] || { echo "Theme folder not found: $THEME_SRC" >&2; exit 1; }
    require_root
    local rel mode="Would install"
    [ "$APPLY" -eq 1 ] && mode="Installing"
    echo "$mode theme folder: $THEME_DEST (0755)"
    while IFS= read -r -d '' rel; do
        rel="${rel#./}"
        echo "  $THEME_DEST/$rel (0644)"
    done < <(list_theme_files)
    echo "$mode drop-in: $DROPIN (0644)"

    local other f
    other="$(other_current_files)"
    if [ -n "$other" ]; then
        echo "Note: these files already set Current= and are left unchanged:"
        while IFS= read -r f; do printf '  %s\n' "$f"; done <<< "$other"
        echo "SDDM reads drop-ins in name order and later values win, so a later file may override Nova."
    fi

    if [ "$APPLY" -ne 1 ]; then
        echo "Dry run: nothing changed. Add --apply to install."
        return 0
    fi

    local dir
    install -d -m 0755 -- "$THEME_DEST"
    while IFS= read -r -d '' rel; do
        rel="${rel#./}"
        dir="$(dirname -- "$rel")"
        [ "$dir" = "." ] || install -d -m 0755 -- "$THEME_DEST/$dir"
        install -m 0644 -- "$THEME_SRC/$rel" "$THEME_DEST/$rel"
    done < <(list_theme_files)

    install -d -m 0755 -- "$CONF_DIR"
    local tmp
    tmp="$(mktemp -- "$CONF_DIR/.50-nova-theme.conf.XXXXXX")"
    trap 'rm -f -- "$tmp"' EXIT
    dropin_content > "$tmp"
    chmod 0644 -- "$tmp"
    mv -f -- "$tmp" "$DROPIN"
    trap - EXIT
    echo "Installed. Select another theme or run '$SELF uninstall --apply' to go back."
}

do_uninstall() {
    require_root
    local mode="Would remove"
    [ "$APPLY" -eq 1 ] && mode="Removing"
    local have_theme=0 have_dropin=0
    if [ -d "$THEME_DEST" ] && [ ! -L "$THEME_DEST" ]; then
        have_theme=1
        echo "$mode theme folder: $THEME_DEST"
    else
        echo "Theme folder not present: $THEME_DEST"
    fi
    if [ -f "$DROPIN" ] && [ ! -L "$DROPIN" ] && grep -Fqx -- "$MARKER" "$DROPIN"; then
        have_dropin=1
        echo "$mode drop-in: $DROPIN"
    elif [ -e "$DROPIN" ] || [ -L "$DROPIN" ]; then
        echo "Leaving $DROPIN: it was not written by this installer."
    else
        echo "Drop-in not present: $DROPIN"
    fi
    if [ "$APPLY" -ne 1 ]; then
        echo "Dry run: nothing changed. Add --apply to remove."
        return 0
    fi
    [ "$have_theme" -eq 1 ] && rm -rf -- "$THEME_DEST"
    [ "$have_dropin" -eq 1 ] && rm -f -- "$DROPIN"
    echo "Removed."
    return 0
}

case "$CMD" in
    preview) do_preview ;;
    install) do_install ;;
    uninstall) do_uninstall ;;
esac
