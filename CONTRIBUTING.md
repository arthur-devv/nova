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

## Review workflow

Every open pull request carries one status label so anyone can see where it stands. The labels only summarise. GitHub's own review state (**Approved**, **Changes requested**) and the check results on the pull request are the source of truth. If a label disagrees with them, trust GitHub and fix the label.

| Label | Meaning |
| --- | --- |
| [`in progress`](https://github.com/arthur-devv/nova/labels/in%20progress) | A draft, or the author is still working on it. Not ready for review. |
| [`under review`](https://github.com/arthur-devv/nova/labels/under%20review) | Ready for review, waiting for or receiving a maintainer's review. |
| [`changes requested`](https://github.com/arthur-devv/nova/labels/changes%20requested) | A maintainer submitted a GitHub review that requests changes. |
| [`approved`](https://github.com/arthur-devv/nova/labels/approved) | A maintainer approved it in a GitHub review and all checks pass. |
| [`on hold`](https://github.com/arthur-devv/nova/labels/on%20hold) | Paused by a maintainer. The reason is in a comment. |

### For contributors

Maintainers set the labels, so you don't need to. Open your pull request as a draft while you are still working on it, and mark it **Ready for review** when it is done. After a review that requests changes, push your fixes, reply to the comments and use **Re-request review**. Your pull request then goes back to `under review`.

### For maintainers

- Keep exactly one status label on each open pull request. When the status changes, remove the old label in the same edit as you add the new one.
- Label a pull request only with the status it has now:
  - `in progress`: it is a draft, or the author has said it isn't ready.
  - `under review`: it is ready for review, or the author has pushed changes and asked for another review.
  - `changes requested`: only after you submit a GitHub review with **Request changes**.
  - `approved`: only after you submit a GitHub review with **Approve** and every check has passed.
  - `on hold`: you have paused it deliberately and left a comment saying why and what would resume it.
- Approve and request changes with GitHub's review feature, never with a label alone. Merging depends on an approving review and passing checks, not on the label.
- If new commits arrive or a check fails after approval, move the pull request back to `under review` until it is reviewed again and the checks pass.
- When taking a pull request off hold, replace `on hold` with the label that matches its GitHub review state.
- Checks for a first-time contributor's pull request wait for a maintainer to approve the workflow run. Approve the run after reading the changes, and don't treat checks that haven't run as passing.
- Remove the status label when a pull request is merged or closed.
- Status labels are for pull requests only. Issues are claimed by commenting on them.

## Conduct
Be kind and constructive. Assume good intent, keep discussion about the work,
and help newcomers. Maintainers may remove comments or contributions that are
abusive or off topic.
