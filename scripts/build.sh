#!/usr/bin/env bash
# build.sh — compile Nova's native components from source.
#
# Builds into an output directory only (default: build/, ignored by Git).
# Nothing is installed; install.sh copies the results when run with --build.
#
#   scripts/build.sh [--out DIR] [component ...]
#
# Components (default: all):
#   floating-bounds  Hyprland plugin  -> DIR/nova-window-bounds-v1_1.so
#   workspace-swipe  Hyprland plugin  -> DIR/nova-workspace-swipe-v1_4_0.so
#   files-plugins    KIO plugins      -> DIR/files/plugins/kf6/{kio,thumbcreator}/*.so
#   nova-idle        Wayland helper   -> DIR/nova-idle
#
# Requirements: gcc, cmake, pkg-config; hyprland headers (both plugins);
# KF6 KIO + Qt 6 (files-plugins); wayland (nova-idle).

set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$REPO/build"
components=()
while (($#)); do
    case "$1" in
        --out) OUT="$(realpath -m "$2")"; shift 2 ;;
        floating-bounds|workspace-swipe|files-plugins|nova-idle) components+=("$1"); shift ;;
        -h|--help) sed -n '2,17p' "$0"; exit 0 ;;
        *) echo "unknown argument: $1" >&2; exit 2 ;;
    esac
done
((${#components[@]})) || components=(floating-bounds workspace-swipe files-plugins nova-idle)
mkdir -p "$OUT"
step() { printf '\n\033[1m▸ %s\033[0m\n' "$*"; }

build_hyprland_plugin() {
    local component="$1" source="$2" binary="$3"
    shift 3
    step "$component (Hyprland $(pkg-config --modversion hyprland))"
    # The plugin ABI is tied to the exact Hyprland build: rebuild after every
    # Hyprland update, or Hyprland refuses to load it.
    g++ -shared -fPIC -O2 -std=c++2b \
        "$REPO/home/.config/hypr/config/$source" \
        $(pkg-config --cflags --libs pixman-1 libdrm hyprland) \
        "$@" \
        -o "$OUT/$binary"
    echo "  $OUT/$binary"
}

build_floating_bounds() {
    build_hyprland_plugin floating-bounds nova-floating-bounds/bounds.cpp nova-window-bounds-v1_1.so
}

build_workspace_swipe() {
    local include_flags
    include_flags=$(pkg-config --cflags libeis-1.0)
    build_hyprland_plugin workspace-swipe nova-workspace-swipe/swipe.cpp nova-workspace-swipe-v1_4_0.so $include_flags
}

build_files_plugins() {
    local src="$REPO/modules/files/src" work="$OUT/.cmake"
    local dest="$OUT/files/plugins/kf6"
    mkdir -p "$dest/kio" "$dest/thumbcreator"
    for p in filesrecent filesmedia; do
        step "files-plugins: $p"
        cmake -S "$src/$p" -B "$work/$p" -DCMAKE_BUILD_TYPE=Release >/dev/null
        cmake --build "$work/$p" --parallel >/dev/null
    done
    cp "$work/filesrecent/filesrecent.so" "$dest/kio/"
    cp "$work/filesmedia/plugins/kf6/thumbcreator/filesmediathumbnail.so" "$dest/thumbcreator/"
    find "$dest" -name '*.so' | sed 's/^/  /'
}

build_nova_idle() {
    step "nova-idle"
    local src="$REPO/home/.local/lib/nova-character"
    gcc -O2 -Wall -o "$OUT/nova-idle" "$src/idle.c" "$src/idle-protocol.c" \
        -lwayland-client
    echo "  $OUT/nova-idle"
}

for c in "${components[@]}"; do
    "build_${c//-/_}"
done
echo
echo "Build complete: $OUT"
