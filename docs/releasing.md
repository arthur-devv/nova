# Releasing Nova

Nova is released from the `main` branch of
[arthur-devv/nova](https://github.com/arthur-devv/nova). Every release is a
git tag `vX.Y.Z` with a GitHub release whose notes come from
`home/.config/hypr/CHANGELOG.md` (the same notes appear in Settings → About
this desktop).

## Version numbers

Nova follows [Semantic Versioning](https://semver.org):

| Change | Example | Bump |
| --- | --- | --- |
| Bug fixes only | 1.0.0 → 1.0.1 | patch |
| New features, compatible settings | 1.0.1 → 1.1.0 | minor |
| Settings format or installation changes that need user action | 1.1.0 → 2.0.0 | major |
| Anything risky that should be tried first | 1.1.0-beta.1 | pre-release |

Pre-releases are offered only to people who chose the **testing** update
channel; the **stable** channel ignores them.

The version is written in three places, which `scripts/release.sh` keeps in
step (CI fails if they disagree):

- `home/.config/hypr/VERSION`
- `system/sddm/nova/metadata.desktop` (`Version=`)
- `README.md` (link to the latest stable release)

## Between releases

Use this public repository for all general Nova changes. Check for concurrent
work before editing. Compare the installer dry run with the live installation,
keep credentials and machine overrides local and preserve personal settings.
Report the commit, pushed refs, check results, release link and any remaining
differences between the installation and the published source.

Fixes and features land on `main` as normal commits once `scripts/ci.sh`
passes. Changes that only touch documentation or tooling do not need a
release. Every new or changed file needs a provenance record
(`docs/provenance/CR-*.yml`), which CI checks.

## Making a release

1. Add a section at the top of `home/.config/hypr/CHANGELOG.md`:

   ```markdown
   ## 1.0.1 — short summary

   - What changed, written for people using Nova.
   ```

2. Write the new version into every file:

   ```sh
   scripts/release.sh prepare 1.0.1
   ```

3. Commit the release:

   ```sh
   git commit -am "Release Nova 1.0.1"
   ```

4. Publish it (marked as a pre-release for `-beta`/`-rc` versions):

   ```sh
   scripts/release.sh publish
   ```

   This runs the local checks, then:

   1. pushes `main` (never forced) and waits for the GitHub Actions run of
      that exact commit on `main` to succeed;
   2. only then creates the annotated tag `v1.0.1` at that commit, pushes it
      and waits for the tag's own run to succeed;
   3. only then creates the GitHub release from the changelog section.

   Nothing is pushed if the tree is dirty, `main` has diverged from GitHub, a
   local check fails, the tag already exists for a different commit or the
   release is already published. No tag is created unless `main`'s run passed,
   and no release unless the tag's run passed too. A run that fails, is
   cancelled, times out or ends in any state other than success stops the
   release, as do no run appearing within 10 minutes
   (`NOVA_CI_START_TIMEOUT`), a run not finishing within an hour
   (`NOVA_CI_TIMEOUT`) or the GitHub API failing repeatedly.

   After a stop, fix the cause with a new commit and publish again. If the run
   failed for a reason outside Nova (a GitHub outage, a mirror problem),
   re-run it in GitHub; once it passes, run `scripts/release.sh publish` again
   on the same commit and it carries on from where it stopped. Published tags
   and releases are never moved or edited.

   `scripts/release.sh wait-ci REF SHA` runs the same CI check on its own, for
   example `scripts/release.sh wait-ci main "$(git rev-parse HEAD)"`.

   When `scripts/ci.sh` has already passed for exactly these files (it records
   a hash in `.git/nova-ci-passed`), publish does not run it a second time. Set
   `NOVA_RECHECK=1` to run it anyway. The quickest order is therefore: prepare,
   run `scripts/ci.sh`, commit, publish.

## After a release

People update by pulling the repository and running the installer again (see
[installation.md](installation.md#updating)). Nova never downloads or installs
updates by itself; if an update source is set in Settings → General, the Guide
reports that a new release exists.
