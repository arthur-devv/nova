#!/usr/bin/env bash
# release.sh — keep Nova's version numbers in step and publish releases.
#
#   scripts/release.sh check            versions agree and the changelog has a
#                                       section for the current version (CI runs this)
#   scripts/release.sh prepare X.Y.Z    write X.Y.Z into every version file; the
#                                       CHANGELOG.md section "## X.Y.Z — …" must exist
#   scripts/release.sh notes [X.Y.Z]   print the release notes for a version
#   scripts/release.sh publish          on a clean, committed main: run the checks,
#                                       tag vX.Y.Z, push main and the tag, and create
#                                       the GitHub release from the changelog section
#
# Versions follow SemVer: X.Y.Z for stable releases, X.Y.Z-beta.N or -rc.N for
# pre-releases (offered only to the "testing" update channel).
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO"

VERSION_FILE=home/.config/hypr/VERSION
SDDM_META=system/sddm/nova/metadata.desktop
CHANGELOG=home/.config/hypr/CHANGELOG.md
README=README.md
REMOTE="${NOVA_RELEASE_REMOTE:-public}"
GH_REPO="${NOVA_RELEASE_REPO:-arthur-devv/nova}"
SEMVER='^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$'

die() { printf 'release: %s\n' "$*" >&2; exit 1; }
current() { tr -d '[:space:]' < "$VERSION_FILE"; }
is_pre() { [[ "$1" == *-* ]]; }
heading() { grep -m1 -E "^## $(sed 's/[.]/\\./g' <<<"$1")( |$)" "$CHANGELOG" || true; }
notes() {  # body of the changelog section for $1, without its heading
  awk -v h="$(heading "$1")" '$0==h {on=1; next} on && /^## / {exit}
    on && NF {while (blank) {print ""; blank--}; print; started=1; next}
    on && started {blank++}' "$CHANGELOG"
}

check() {
  local v errs=0 sddm
  v=$(current)
  [[ "$v" =~ $SEMVER ]] || { echo "release: $VERSION_FILE: '$v' is not a SemVer version"; errs=1; }
  sddm=$(sed -n 's/^Version=//p' "$SDDM_META")
  [ "$sddm" = "$v" ] || { echo "release: $SDDM_META says $sddm, VERSION says $v"; errs=1; }
  [ -n "$(heading "$v")" ] || { echo "release: $CHANGELOG has no '## $v' section"; errs=1; }
  if ! is_pre "$v"; then
    grep -q "releases/tag/v$v)" "$README" || { echo "release: $README does not link the v$v release"; errs=1; }
  fi
  [ "$errs" = 0 ] && echo "release: version $v is consistent"
  return "$errs"
}

prepare() {
  local v="${1:-}" old
  [[ "$v" =~ $SEMVER ]] || die "usage: release.sh prepare X.Y.Z[-beta.N]"
  old=$(current)
  [ "$(printf '%s\n%s\n' "$old" "$v" | sort -V | tail -1)" = "$v" ] && [ "$v" != "$old" ] \
    || die "$v is not newer than $old"
  [ -n "$(heading "$v")" ] || die "write the '## $v — summary' section in $CHANGELOG first"
  printf '%s\n' "$v" > "$VERSION_FILE"
  sed -i "s/^Version=.*/Version=$v/" "$SDDM_META"
  if ! is_pre "$v"; then
    sed -i -E "s|^\*\*\[Nova [^]]*\]\(https://github.com/$GH_REPO/releases/tag/v[^)]*\)\*\*.*|**[Nova $v](https://github.com/$GH_REPO/releases/tag/v$v)** is the latest stable release.|" "$README"
  fi
  check
  echo "release: now run scripts/ci.sh, commit (\"Release Nova $v\") and run release.sh publish"
}

publish() {
  local v title flags=()
  v=$(current)
  check >/dev/null || { check; exit 1; }
  [ "$(git rev-parse --abbrev-ref HEAD)" = main ] || die "releases are made from main"
  [ -z "$(git status --porcelain)" ] || die "commit or stash your changes first"
  git rev-parse -q --verify "refs/tags/v$v" >/dev/null && die "tag v$v already exists"
  git fetch -q "$REMOTE" main
  git merge-base --is-ancestor "$REMOTE/main" HEAD || die "main has diverged from $REMOTE/main"
  passed="$(git rev-parse --absolute-git-dir)/nova-ci-passed"
  if [ -z "${NOVA_RECHECK:-}" ] && [ -f "$passed" ] && [ "$(cat "$passed")" = "$(scripts/tree-hash.sh)" ]; then
    echo "release: scripts/ci.sh already passed for these exact files (NOVA_RECHECK=1 runs it again)"
  else
    log=$(mktemp); trap 'rm -f "$log"' EXIT
    if ! scripts/ci.sh >"$log" 2>&1; then
      grep -E '^(FAIL|      )' "$log" >&2 || tail -n 20 "$log" >&2
      die "checks failed; nothing was published"
    fi
    tail -n 1 "$log"
  fi
  title="Nova $(heading "$v" | sed 's/^## //')"
  if is_pre "$v"; then flags+=(--prerelease); else flags+=(--latest); fi
  git tag -a "v$v" -m "$title"
  git push "$REMOTE" main "refs/tags/v$v"
  notes "$v" | gh release create "v$v" -R "$GH_REPO" --title "$title" --notes-file - --verify-tag "${flags[@]}"
  echo "release: published $title"
}

case "${1:-}" in
  check) check ;;
  prepare) prepare "${2:-}" ;;
  notes) notes "${2:-$(current)}" ;;
  publish) publish ;;
  *) sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
