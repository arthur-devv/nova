# Contributing to Nova

Thank you for helping. Bug reports, fixes, translations of wording and design
suggestions are all welcome.

## Reporting a problem
Open an issue with:
- what you did, what you expected and what happened;
- your Hyprland and Quickshell versions (`hyprctl version`, `quickshell --version`);
- the relevant log lines. Quickshell keeps its log under
  `$XDG_RUNTIME_DIR/quickshell/by-id/*/log.log`.

Remove personal details (user names, host names, network names, device names)
from logs and screenshots before you post them. Security problems should not
be reported in public issues; see [SECURITY.md](SECURITY.md).

## Making a change
1. Fork the repository and create a branch for one change.
2. Keep to the existing style of the file you edit. Shell parts are QML with
   small JavaScript helpers; services are Python 3 with the standard library.
3. Never run external commands through a shell string or `eval`; pass
   argument lists.
4. Add or update tests next to the code (`tests/<component>/`). Tests must run
   in a clean environment and must never read or write your real home folder.
5. Run the full suite before opening a pull request:

   ```sh
   scripts/ci.sh
   ```

   It runs syntax checks, unit and QML tests, an installation into a temporary
   home, provenance checks and secret scanning.
6. Describe what changed and why in the pull request.

## Origin of contributions
Nova keeps a record of where every file comes from (`docs/provenance/`).
Only contribute work you wrote yourself or that is under a licence compatible
with MIT, and say so in the pull request. Do not copy code from other desktop
configurations or dotfiles, even with small changes; describe the behaviour you
want instead and write it fresh. If you add third-party files, keep their
licence notices and list them in `NOTICE.md`.

By contributing you agree that your contribution is licensed under the MIT
licence in `LICENSE`.

## Conduct
Be kind and constructive. Assume good intent, keep discussion about the work,
and help newcomers. Maintainers may remove comments or contributions that are
abusive or off topic.
