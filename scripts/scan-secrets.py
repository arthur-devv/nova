#!/usr/bin/env python3
"""Scan the repository working tree for secrets and personal data.

Standard library only, so it runs on a fresh Arch install with no extra
packages. Matched values are always masked in the output. This complements,
but does not replace, a dedicated scanner such as gitleaks.

Severities:
  HIGH    credential patterns or secret-bearing files — must be fixed
  REVIEW  personal or machine data — acceptable only by deliberate decision
  INFO    context (e.g. binary files that cannot be text-scanned)

Exit status is 1 if any HIGH finding exists, otherwise 0.

Usage: scripts/scan-secrets.py [--quiet-info] [path ...]
"""
import math
import os
import re
import sys
from collections import Counter
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
SKIP_DIRS = {".git"}

HIGH_PATTERNS = {
    "private key block":   r"-----BEGIN (?:RSA |EC |DSA |OPENSSH |PGP )?PRIVATE KEY",
    "AWS access key":      r"\b(?:AKIA|ASIA)[0-9A-Z]{16}\b",
    "GitHub token":        r"\b(?:gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{50,})\b",
    "Google API key":      r"\bAIza[0-9A-Za-z_-]{35}\b",
    "Google OAuth token":  r"\bya29\.[0-9A-Za-z_-]{20,}",
    "OAuth client secret": r"\bGOCSPX-[0-9A-Za-z_-]{20,}",
    "OpenAI/Anthropic key": r"\bsk-(?:ant-|proj-)?[A-Za-z0-9_-]{20,}",
    "Slack token":         r"\bxox[abprs]-[A-Za-z0-9-]{10,}",
    "Stripe key":          r"\b[rs]k_(?:live|test)_[A-Za-z0-9]{20,}",
    "JSON web token":      r"\beyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}",
    "URL with password":   r"[a-z][a-z0-9+.-]*://[^/\s:@]+:[^/\s@]{3,}@",
    "secret assignment":   (r"(?i)\b[A-Za-z0-9_]*(?:api[_-]?key|secret|token|passwd|password|client[_-]?secret)"
                            r"[A-Za-z0-9_]*\s*[:=]\s*['\"]?([A-Za-z0-9_\-+/=.]{16,})"),
}
REVIEW_PATTERNS = {
    "email address":       r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b",
    "private IPv4":        r"\b(?:10|192\.168|172\.(?:1[6-9]|2\d|3[01]))(?:\.\d{1,3}){2,3}\b",
    "absolute home path":  r"/home/[a-z_][a-z0-9_-]*/",
    "SSH public key":      r"\bssh-(?:ed25519|rsa) AAAA[0-9A-Za-z+/]{40,}",
    "monitor serial":      r"desc:[A-Z]{2,}[^,\n]*\b[A-Z0-9]{10,}\b",
}
SECRET_FILENAMES = re.compile(
    r"(?i)(^\.env$|^\.env\.(?!example$)|\.pem$|\.key$|^id_(rsa|ed25519)|credential|"
    r"client_secret|\.netrc$|\.gpg$|cookie|token(?!s?\.(qml|js|json)$))")
# Placeholders and design-token identifiers that are not secrets.
ALLOW_VALUES = re.compile(r"(?i)^(your|example|changeme|placeholder|xxx+|<|\$\{|\$[A-Z_]+|none|null|true|false)|.*planted")
# Dotted code references such as Logic.THEME.tokens are identifiers, not secrets.
CODE_REFERENCE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)+$")
ALLOW_EMAILS = re.compile(r"(?i)(^git@github\.com$|@(example\.(com|org)|users\.noreply\.github\.com|localhost)$)")

compiled_high = {k: re.compile(v) for k, v in HIGH_PATTERNS.items()}
compiled_review = {k: re.compile(v) for k, v in REVIEW_PATTERNS.items()}


def mask(s):
    s = s.strip()
    return f"{s[:4]}…({len(s)} chars)" if len(s) > 6 else "…"


def entropy(s):
    counts = Counter(s)
    return -sum(c / len(s) * math.log2(c / len(s)) for c in counts.values())


def is_binary(path):
    try:
        with open(path, "rb") as f:
            return b"\0" in f.read(8192)
    except OSError:
        return True


def scan_file(path, rel, findings):
    if SECRET_FILENAMES.search(path.name):
        findings.append(("HIGH", rel, 0, "secret-bearing filename", path.name))
    if is_binary(path):
        findings.append(("INFO", rel, 0, "binary file (not text-scanned)", f"{path.stat().st_size} bytes"))
        return
    try:
        text = path.read_text(errors="replace")
    except OSError as e:
        findings.append(("INFO", rel, 0, "unreadable", str(e)))
        return
    for n, line in enumerate(text.splitlines(), 1):
        if len(line) > 4000:  # minified/embedded data: check only the strong patterns
            line = line[:4000]
        for label, rx in compiled_high.items():
            for m in rx.finditer(line):
                value = m.group(m.lastindex or 0)
                if label == "secret assignment":
                    if ALLOW_VALUES.match(value) or CODE_REFERENCE.match(value) or entropy(value) < 3.5:
                        continue
                findings.append(("HIGH", rel, n, label, mask(value)))
        for label, rx in compiled_review.items():
            for m in rx.finditer(line):
                value = m.group(0)
                if label == "email address" and ALLOW_EMAILS.search(value):
                    continue
                findings.append(("REVIEW", rel, n, label, mask(value) if label != "absolute home path" else value))


def display(p):
    try:
        return str(p.relative_to(REPO))
    except ValueError:
        return str(p)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    quiet_info = "--quiet-info" in sys.argv
    roots = [Path(a).resolve() for a in args] or [REPO]
    findings, scanned = [], 0
    for root in roots:
        for dirpath, dirnames, filenames in os.walk(root):
            dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
            for name in filenames:
                p = Path(dirpath) / name
                if p.is_symlink():
                    findings.append(("REVIEW", display(p), 0, "symlink", os.readlink(p)))
                    continue
                scanned += 1
                scan_file(p, display(p), findings)

    order = {"HIGH": 0, "REVIEW": 1, "INFO": 2}
    findings.sort(key=lambda f: (order[f[0]], f[3], f[1], f[2]))
    for sev, rel, line, label, detail in findings:
        if quiet_info and sev == "INFO":
            continue
        loc = f"{rel}:{line}" if line else rel
        print(f"{sev:6}  {label:30}  {loc}  {detail}")
    totals = Counter(f[0] for f in findings)
    print(f"\nscanned {scanned} files — HIGH {totals['HIGH']}, REVIEW {totals['REVIEW']}, INFO {totals['INFO']}")
    sys.exit(1 if totals["HIGH"] else 0)


if __name__ == "__main__":
    main()
