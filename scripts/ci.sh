#!/usr/bin/env bash
# ci.sh — Nova's checks. Runs the same way locally and in GitHub Actions.
#
#   scripts/ci.sh            run every check whose tools are installed
#   CI_STRICT=1 scripts/ci.sh   treat a missing tool as a failure (used in CI)
#
# Nothing here touches $HOME, the running session or the network.
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO"
fail=0 pass=0 skip=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
export PYTHONDONTWRITEBYTECODE=1 PYTHONPYCACHEPREFIX="$TMP/pycache"

ok()   { printf 'PASS  %s\n' "$1"; pass=$((pass+1)); }
bad()  { printf 'FAIL  %s\n' "$1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/      /'; fail=$((fail+1)); }
miss() { if [ "${CI_STRICT:-0}" = 1 ]; then bad "$1 (missing tool: $2)"; else printf 'SKIP  %s (missing tool: %s)\n' "$1" "$2"; skip=$((skip+1)); fi; }
pending() { printf 'PEND  %s — %s\n' "$1" "$2"; skip=$((skip+1)); }
files() { git ls-files -z --cached --others --exclude-standard "$@" 2>/dev/null | xargs -0 -r -n1 sh -c '[ -f "$0" ] && [ ! -L "$0" ] && echo "$0"'; }

# 1. Shell syntax (bash -n) for *.sh and extension-less bash scripts
out=""
while IFS= read -r f; do
  shebang=$(head -n1 "$f" | grep -E '^#!' || true)
  if [ -n "$shebang" ]; then grep -qE '\b(ba)?sh\b' <<<"$shebang" || continue
  else case "$f" in *.sh) ;; *) continue ;; esac; fi
  e=$(bash -n "$f" 2>&1 </dev/null) || out+="$f: $e"$'\n'
done < <(files)
[ -z "$out" ] && ok "shell syntax" || bad "shell syntax" "$out"

# 2. ShellCheck (errors only) when available
if command -v shellcheck >/dev/null; then
  # *.sh files only; a few helpers keep a .sh name but are Python (shebang decides)
  mapfile -t sh < <(files '*.sh' | while IFS= read -r f; do
    head -n1 "$f" | grep -qE '^#!' && ! head -n1 "$f" | grep -qE '\b(ba|da|k)?sh\b' && continue; echo "$f"; done)
  e=$(shellcheck -S error "${sh[@]}" 2>&1) && ok "shellcheck (errors)" || bad "shellcheck (errors)" "$e"
else miss "shellcheck (errors)" shellcheck; fi

# 3. Python syntax
out=""
while IFS= read -r f; do
  case "$f" in *.py) ;; *) head -c 64 "$f" | grep -qE '^#!.*python' || continue ;; esac
  e=$(python3 -I -c 'import ast,sys; ast.parse(open(sys.argv[1],"rb").read(), sys.argv[1])' "$f" 2>&1 </dev/null) || out+="$e"$'\n'
done < <(files)
[ -z "$out" ] && ok "python syntax" || bad "python syntax" "$out"

# 4. JSON validity
out=""
while IFS= read -r f; do
  e=$(python3 -I -c 'import json,sys; json.load(open(sys.argv[1]))' "$f" 2>&1 </dev/null) || out+="$f: ${e##*$'\n'}"$'\n'
done < <(files '*.json')
[ -z "$out" ] && ok "json validity" || bad "json validity" "$out"

# 5. Lua syntax (Hyprland Lua configuration)
if command -v luac >/dev/null; then
  out=""; while IFS= read -r f; do e=$(luac -p "$f" 2>&1 </dev/null) || out+="$e"$'\n'; done < <(files '*.lua')
  [ -z "$out" ] && ok "lua syntax" || bad "lua syntax" "$out"
else miss "lua syntax" luac; fi

# 6. QML syntax (qmlformat parses every file; Quickshell types need no runtime)
QMLFORMAT=$(ls /usr/lib/qt6/bin/qmlformat 2>/dev/null || command -v qmlformat6 || command -v qmlformat || true)
if [ -n "$QMLFORMAT" ]; then
  out=""; while IFS= read -r f; do e=$("$QMLFORMAT" "$f" 2>&1 >/dev/null </dev/null) || out+="$f: $e"$'\n'; done < <(files '*.qml')
  [ -z "$out" ] && ok "qml syntax" || bad "qml syntax" "$out"
else miss "qml syntax" qmlformat; fi

# Every test runs in a clean environment: no inherited XDG paths, display or
# session bus, so no test can read or write the real desktop's files.
mkdir -p "$TMP/home"
CLEAN=(env -i PATH="$PATH" LANG=C.UTF-8 HOME="$TMP/home" XDG_CONFIG_HOME="$TMP/home/.config"
       XDG_CACHE_HOME="$TMP/home/.cache" XDG_STATE_HOME="$TMP/home/.local/state"
       XDG_DATA_HOME="$TMP/home/.local/share" NOVA_SKIP_TIMING=1)

# 7. QML unit tests (offscreen)
RUNNER=$(ls /usr/lib/qt6/bin/qmltestrunner 2>/dev/null || command -v qmltestrunner6 || command -v qmltestrunner || true)
if [ -n "$RUNNER" ]; then
  for d in $(find tests -name 'tst_*.qml' -printf '%h\n' | sort -u); do
    rt="$TMP/rt-${d//\//_}"; mkdir -m 700 -p "$rt"
    if [ -f "$d/test_qml.py" ]; then continue; fi   # QML driven by the component's Python tests
    h=""; for c in run.sh run_qml.sh; do [ -f "$d/$c" ] && h="$d/$c" && break; done
    if [ -n "$h" ]; then   # component-specific shell harness (needs Quickshell); private D-Bus
      DBR=$(command -v dbus-run-session || true)
      e=$("${CLEAN[@]}" XDG_RUNTIME_DIR="$rt" QT_QPA_PLATFORM=offscreen \
          timeout 600 $DBR bash "$h" 2>&1 </dev/null) \
        && ok "qml tests: $d ($(grep -c 'PASS' <<<"$e") PASS lines)" || bad "qml tests: $d" "$e"
      continue
    fi
    if [ -f "$d/run_qml_tests.py" ]; then   # component-specific harness (e.g. needs Quickshell)
      e=$("${CLEAN[@]}" XDG_RUNTIME_DIR="$rt" QT_QPA_PLATFORM=offscreen timeout 600 python3 "$d/run_qml_tests.py" 2>&1 </dev/null) \
        && ok "qml tests: $d ($(tail -1 <<<"$e"))" || bad "qml tests: $d" "$e"
      continue
    fi
    e=$(cd "$REPO" && "${CLEAN[@]}" XDG_RUNTIME_DIR="$rt" QT_QPA_PLATFORM=offscreen \
        "$RUNNER" -input "$d" -import "$REPO/home/.config/hypr/scripts/quickshell" 2>&1 </dev/null) \
      && ok "qml tests: $d ($(grep -o 'Totals: [0-9]* passed' <<<"$e" | head -1))" || bad "qml tests: $d" "$e"
  done
else miss "qml unit tests" qmltestrunner; fi

# 8. Python unit tests
for d in home/.local/lib/nova-character $(find tests -name 'test_*.py' -printf '%h\n' | sort -u); do
  case "$d" in home/*) s=tests t=tests ;; *) s=. t=. ;; esac
  rt="$TMP/rt-py-${d//\//_}"; mkdir -m 700 -p "$rt" "$TMP/home"
  e=$(cd "$d" && "${CLEAN[@]}" XDG_RUNTIME_DIR="$rt" QT_QPA_PLATFORM=offscreen \
      PYTHONPATH="$REPO/home/.local/lib/nova" PATH="$REPO/home/.local/bin:$PATH" \
      timeout 600 python3 -m unittest discover -s "$s" -t "$t" 2>&1 </dev/null) \
    && ok "python tests: $d ($(grep -o 'Ran [0-9]* tests' <<<"$e"))" || bad "python tests: $d" "$e"
done

# 9. Native helper compiles (warnings are errors)
if command -v cc >/dev/null && pkg-config --exists wayland-client 2>/dev/null; then
  d=home/.local/lib/nova-character
  e=$(cc -std=c11 -Wall -Werror -O2 -o "$TMP/nova-idle" "$d/idle.c" "$d/idle-protocol.c" $(pkg-config --cflags --libs wayland-client) 2>&1) \
    && ok "nova-idle compiles" || bad "nova-idle compiles" "$e"
else miss "nova-idle compiles" "cc + wayland-client"; fi

# 10. Provenance: every file has a recorded origin
e=$(python3 -I scripts/check-provenance.py "$REPO" 2>&1) && ok "provenance" || bad "provenance" "$e"

# 10a. Dependencies: one well-formed list, matched by the installation guide;
# GitHub Actions installs from it rather than from a copy
e=$(python3 -I scripts/deps.py check 2>&1) \
  && { grep -q 'scripts/deps.py packages core files terminal build' .github/workflows/ci.yml \
       || { e="ci.yml does not install from scripts/deps.py"; false; }; } \
  && ok "dependency list" || bad "dependency list" "$e"

# 10b. Version numbers agree (VERSION, SDDM theme, README, changelog)
e=$(scripts/release.sh check 2>&1) && ok "version consistency" || bad "version consistency" "$e"

# 11. Secrets and personal data
e=$(python3 -I scripts/scan-secrets.py --quiet-info 2>&1) && ok "secret scan" || bad "secret scan" "$e"
GL=$(command -v gitleaks || ls "$HOME"/.local/opt/gitleaks/*/gitleaks 2>/dev/null | tail -1 || true)
if [ -n "$GL" ]; then
  e=$("$GL" dir . --redact --no-banner --exit-code 1 2>&1) && ok "gitleaks" || bad "gitleaks" "$e"
else miss "gitleaks" gitleaks; fi

# 12. Installer end-to-end into a throwaway home
# (clean environment; a second run must change nothing)
mkdir -p "$TMP/target"
e=$("${CLEAN[@]}" ./install.sh --target "$TMP/target" --modules all --apply 2>&1) \
  && e2=$("${CLEAN[@]}" ./install.sh --target "$TMP/target" --modules all 2>&1) \
  && grep -q "NEW 0  UPDATE 0" <<<"$e2" \
  && [ -f "$TMP/target/.config/nova/settings.json" ] && [ -f "$TMP/target/.config/hypr/nova/settings.lua" ] \
  && ok "installer into temporary home (idempotent)" || bad "installer into temporary home" "$e"$'\n'"${e2:-}"

printf '\nci: %d passed, %d failed, %d skipped or pending\n' "$pass" "$fail" "$skip"
# Remember which files passed, so release.sh publish need not run this again.
if [ "$fail" -eq 0 ] && gd=$(git -C "$(dirname "$0")/.." rev-parse --absolute-git-dir 2>/dev/null); then
  "$(dirname "$0")/tree-hash.sh" > "$gd/nova-ci-passed" 2>/dev/null || rm -f "$gd/nova-ci-passed"
fi
[ "$fail" -eq 0 ]
