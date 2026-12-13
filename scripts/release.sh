#!/usr/bin/env bash
# release.sh — keep Nova's version numbers in step and publish releases.
#
#   scripts/release.sh check            versions agree and the changelog has a
#                                       section for the current version (CI runs this)
#   scripts/release.sh prepare X.Y.Z    write X.Y.Z into every version file; the
#                                       CHANGELOG.md section "## X.Y.Z — …" must exist
#   scripts/release.sh notes [X.Y.Z]   print the release notes for a version
#   scripts/release.sh publish          on a clean, committed main: run the checks,
#                                       push main, wait for GitHub CI to pass on that
#                                       exact commit, then tag vX.Y.Z, push the tag,
#                                       wait for the tag's CI and create the GitHub
#                                       release from the changelog section
#   scripts/release.sh wait-ci REF SHA  wait for the newest CI run of a push of SHA to
#                                       REF (a branch or tag) and fail unless it passed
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

CI_TIMEOUT="${NOVA_CI_TIMEOUT:-3600}"        # seconds to wait for a run to finish
CI_START_TIMEOUT="${NOVA_CI_START_TIMEOUT:-600}"  # seconds to wait for a run to appear
CI_POLL="${NOVA_CI_POLL:-20}"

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

# wait_ci REF SHA: succeed only when the newest CI run for a push of exactly SHA
# to REF has completed with "success". Any other conclusion (failure, cancelled,
# timed_out, skipped, action_required, ...), no run at all, a run that never
# finishes, or a GitHub API that keeps failing stops the release. A run that is
# re-run in GitHub reports its latest attempt, so publish can be repeated after
# a successful re-run.
wait_ci() {
  local ref="$1" sha="$2" start=$SECONDS api_errors=0 out status conclusion url last=""
  [[ "$sha" =~ ^[0-9a-f]{40}$ ]] || die "wait-ci needs a full commit hash, not '$sha'"
  echo "release: waiting for GitHub CI on $ref at ${sha:0:12}"
  while :; do
    if out=$(gh api -X GET "repos/$GH_REPO/actions/workflows/ci.yml/runs" \
          -f head_sha="$sha" -f branch="$ref" -f event=push -f per_page=50 \
          --jq '.workflow_runs | sort_by(.created_at) | last
                | [(.status // ""), (.conclusion // ""), (.html_url // "")] | join("|")' 2>&1); then
      api_errors=0
      IFS='|' read -r status conclusion url <<<"$(tail -n 1 <<<"$out")"
    else
      api_errors=$((api_errors + 1))
      [ "$api_errors" -lt 5 ] || die "cannot read GitHub CI status for $ref: $out"
      status=unknown conclusion="" url=""
    fi
    case "$status/$conclusion" in
      completed/success) echo "release: CI passed for $ref at ${sha:0:12}: $url"; return 0 ;;
      completed/*) die "CI for $ref at ${sha:0:12} ended with '${conclusion:-no conclusion}': $url" ;;
      /) [ $((SECONDS - start)) -lt "$CI_START_TIMEOUT" ] \
           || die "no CI run appeared for $ref at ${sha:0:12} within ${CI_START_TIMEOUT}s" ;;
    esac
    [ $((SECONDS - start)) -lt "$CI_TIMEOUT" ] \
      || die "CI for $ref at ${sha:0:12} did not finish within ${CI_TIMEOUT}s (last state: ${status:-none}) $url"
    if [ "$status" != "$last" ] && [ -n "$status" ] && [ "$status" != unknown ]; then
      echo "release: CI $status: $url"
    fi
    last=$status
    sleep "$CI_POLL"
  done
}

# remote_tag TAG: the commit TAG names on GitHub, or nothing if it does not exist.
remote_tag() {
  local lines
  lines=$(git ls-remote --tags "$REMOTE" "refs/tags/$1" "refs/tags/$1^{}") || die "cannot list tags on $REMOTE"
  awk -v t="refs/tags/$1" '$2 == t"^{}" {p=$1} $2 == t {c=$1} END {print (p ? p : c)}' <<<"$lines"
}

publish() {
  local v title tag sha remote_sha flags=()
  v=$(current); tag="v$v"
  check >/dev/null || { check; exit 1; }
  command -v gh >/dev/null || die "publishing needs the GitHub CLI (gh)"
  [ "$(git rev-parse --abbrev-ref HEAD)" = main ] || die "releases are made from main"
  [ -z "$(git status --porcelain)" ] || die "commit or stash your changes first"
  sha=$(git rev-parse HEAD)
  # An existing tag is never moved: publish may only resume a release of the same commit.
  if git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
    [ "$(git rev-parse "refs/tags/$tag^{commit}")" = "$sha" ] || die "tag $tag already exists for another commit"
  fi
  remote_sha=$(remote_tag "$tag")
  [ -z "$remote_sha" ] || [ "$remote_sha" = "$sha" ] || die "tag $tag already exists on $REMOTE for another commit"
  if gh release view "$tag" -R "$GH_REPO" >/dev/null 2>&1; then die "release $tag is already published"; fi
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
  # 1. main first: nothing is tagged until GitHub CI has passed on this exact commit.
  git push "$REMOTE" "$sha:refs/heads/main"
  wait_ci main "$sha" || exit 1
  # 2. the tag, at the commit that passed (also when main has moved on meanwhile).
  title="Nova $(heading "$v" | sed 's/^## //')"
  git rev-parse -q --verify "refs/tags/$tag" >/dev/null || git tag -a "$tag" -m "$title" "$sha"
  git push "$REMOTE" "refs/tags/$tag"
  [ "$(remote_tag "$tag")" = "$sha" ] || die "tag $tag on $REMOTE does not point at ${sha:0:12}"
  wait_ci "$tag" "$sha" || exit 1
  # 3. the release, only once both runs are green.
  if is_pre "$v"; then flags+=(--prerelease); else flags+=(--latest); fi
  notes "$v" | gh release create "$tag" -R "$GH_REPO" --title "$title" --notes-file - --verify-tag "${flags[@]}"
  echo "release: published $title"
}

case "${1:-}" in
  check) check ;;
  prepare) prepare "${2:-}" ;;
  notes) notes "${2:-$(current)}" ;;
  publish) publish ;;
  wait-ci) [ $# -eq 3 ] || die "usage: release.sh wait-ci REF SHA"; wait_ci "$2" "$3" ;;
  *) sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
esac
