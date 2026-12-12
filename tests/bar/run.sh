#!/bin/bash
# Stages a throw-away shell folder (reference parts, stubs, the bar under test)
# and runs the Qt Quick tests headless. Usage: run.sh [REF_DIR] [extra qmltestrunner args]
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
ref=${1:-}; shift || true
# Reference parts: the sandbox inbox, else the repository shell folder.
if [ -z "$ref" ]; then [ -d /mission/inbox ] && ref=/mission/inbox || ref=$repo/home/.config/hypr/scripts/quickshell; fi
bar_src=$repo/home/.config/hypr/scripts/quickshell/bar
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
sh=$stage/shell
mkdir -p "$sh/bar" "$stage/home"
for f in NovaThemeLogic.js WorkspaceStrip.qml BarStatusIcon.qml AuroraMarkBar.svg; do
  cp "$ref/$f" "$sh/$f"
done
cp "$here"/stubs/*.qml "$sh/"
# The character and music parts live in their own folders in the shell.
mkdir -p "$sh/character" "$sh/music"
sed -i '1a import "../"' "$sh/CharacterBar.qml" "$sh/MusicBar.qml"
mv "$sh/CharacterBar.qml" "$sh/character/"; echo "CharacterBar 1.0 CharacterBar.qml" > "$sh/character/qmldir"
mv "$sh/MusicBar.qml" "$sh/music/"; echo "MusicBar 1.0 MusicBar.qml" > "$sh/music/qmldir"
cp "$bar_src"/* "$sh/bar/"
cp "$here"/tst_*.qml "$stage/"
cp "$here"/../../home/.config/hypr/scripts/quickshell/bar/BarLogic.js "$stage/" 
# qmldir files so singletons resolve under qmltestrunner
{ for s in NovaScale NovaColors CalendarService UiPreferences DesktopNavigation NovaStatus BarDisplay MediaService StubKnobs AuroraControl AuroraTheme; do echo "singleton $s 1.0 $s.qml"; done
  for c in MenuTheme WorkspaceStrip BarStatusIcon BarTooltip VolumeWheel; do echo "$c 1.0 $c.qml"; done
} > "$sh/qmldir"
( cd "$sh/bar"; for f in *.qml; do n=${f%.qml}; echo "$n 1.0 $f"; done; echo "internal BarLogic"; ) > "$sh/bar/qmldir"
sed -i '/^internal/d' "$sh/bar/qmldir"
export HOME=$stage/home XDG_CONFIG_HOME=$stage/home/.config XDG_CACHE_HOME=$stage/home/.cache
export QT_QPA_PLATFORM=offscreen
exec /usr/lib/qt6/bin/qmltestrunner -input "$stage" "$@"
