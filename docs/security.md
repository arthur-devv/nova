# Security checks

- `scripts/scan-secrets.py`: standard-library scanner for credentials and
  personal data. Matched values are masked in its output.
- `scripts/scan-gitleaks.sh`: runs Gitleaks when it is installed. It looks for
  `gitleaks` on `PATH`, then in `~/.local/opt/gitleaks/<version>/`.
- `scripts/ci.sh` runs both on every change.

Report a vulnerability privately through GitHub's security advisory form on the
repository rather than in a public issue.
