#!/usr/bin/env bash
# Usage: make_fixture.sh <outdir>   (outdir must be new/empty)
# Builds a shell-root fixture: reference Nova files, inert stubs for the
# singletons they need, and the component under test.
set -euo pipefail
out=$1
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo=$(cd "$here/../../home/.config/hypr/scripts/quickshell" && pwd)
ref=/mission/inbox
[ -d "$ref" ] || ref=""
mkdir -p "$out/premium" "$out/battery"
for f in MenuTheme.qml NovaColors.qml NovaScale.qml NovaThemeLogic.js; do
  if [ -n "$ref" ]; then cp "$ref/$f" "$out/$f"; else cp "$repo/$f" "$out/$f"; fi
done
if [ -n "$ref" ]; then cp "$ref/Panel.qml" "$out/premium/Panel.qml"; else cp "$repo/premium/Panel.qml" "$out/premium/Panel.qml"; fi
cp -r "$here/stubs/". "$out/"
cp "$repo/battery/"* "$out/battery/"
