#!/usr/bin/env python3
"""deps.py — read packages/dependencies.tsv, Nova's single list of dependencies.

  scripts/deps.py packages LAYER...   print the package names of those layers,
                                      one per line, without duplicates
  scripts/deps.py check               the list is well formed, and the table in
                                      docs/installation.md names the same packages

GitHub Actions installs `packages core files terminal build`, so a dependency
added to the list is tested without editing the workflow.
"""
import pathlib
import re
import sys

REPO = pathlib.Path(__file__).resolve().parent.parent
TSV = REPO / "packages/dependencies.tsv"
DOC = REPO / "docs/installation.md"
LAYERS = {"core", "files", "terminal", "build", "optional"}
PACKAGE = re.compile(r"^[a-z0-9@._+-]+$")


def rows():
    """(line number, layer, package, check, purpose) for every entry."""
    out = []
    for n, line in enumerate(TSV.read_text(encoding="utf-8").splitlines(), 1):
        if not line.strip() or line.startswith("#"):
            continue
        out.append((n, *line.split("\t")))
    return out


def problems(docs=True):
    errs, seen = [], set()
    for n, *cols in rows():
        where = f"{TSV.relative_to(REPO)}:{n}"
        if len(cols) != 4 or not all(c.strip() for c in cols):
            errs.append(f"{where}: expected 4 non-empty tab-separated columns")
            continue
        layer, package, check, _ = cols
        if layer not in LAYERS and not layer.startswith("profile:"):
            errs.append(f"{where}: unknown layer '{layer}'")
        if not PACKAGE.match(package):
            errs.append(f"{where}: '{package}' is not a package name")
        if check != check.strip() or " " in check:
            errs.append(f"{where}: check '{check}' must be one command or absolute path")
        if (layer, package) in seen:
            errs.append(f"{where}: {package} is listed twice in layer {layer}")
        seen.add((layer, package))
    if errs or not docs:
        return errs
    # The installation guide's table must match the list (profiles are documented with their profile).
    want = {}
    for _, layer, package, _, _ in rows():
        if not layer.startswith("profile:"):
            want.setdefault(layer, set()).add(package)
    have = {}
    for line in DOC.read_text(encoding="utf-8").splitlines():
        m = re.match(r"^\|\s*(core|optional|module `(\w+)`|`--build`)\s*\|(.*)\|\s*$", line)
        if not m:
            continue
        layer = m.group(2) or {"`--build`": "build"}.get(m.group(1), m.group(1))
        cell = re.sub(r"\([^)]*\)", "", m.group(3))
        have[layer] = {p.strip() for p in cell.split(",") if p.strip()}
    for layer in sorted(set(want) | set(have)):
        missing = sorted(want.get(layer, set()) - have.get(layer, set()))
        extra = sorted(have.get(layer, set()) - want.get(layer, set()))
        if missing:
            errs.append(f"{DOC.relative_to(REPO)}: layer {layer} does not list {', '.join(missing)}")
        if extra:
            errs.append(f"{DOC.relative_to(REPO)}: layer {layer} lists {', '.join(extra)}, which {TSV.name} does not")
    return errs


def main(argv):
    if len(argv) >= 2 and argv[0] == "packages":
        unknown = [l for l in argv[1:] if l not in LAYERS and not l.startswith("profile:")]
        if unknown:
            sys.exit(f"deps: unknown layer {', '.join(unknown)}")
        if errs := problems(docs=False):
            sys.exit("\n".join(errs))
        printed = set()
        for _, layer, package, _, _ in rows():
            if layer in argv[1:] and package not in printed:
                print(package)
                printed.add(package)
        return 0
    if argv == ["check"]:
        errs = problems()
        print("\n".join(errs) if errs else f"deps: {len(rows())} entries, docs agree")
        return 1 if errs else 0
    sys.exit(__doc__.strip())


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
