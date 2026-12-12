# Provenance

`scripts/check-provenance.py` requires every file in the repository to be covered
by one of these:

- **`originals.tsv`**: `path`, `sha256`, `class`, `review` (tab-separated).
  - `original`: written for Nova, carried over unchanged after review.
  - `original-edited`: as above, with the edit described in `review`.
  - `third-party:<SPDX>`: someone else's work under the named licence (see `NOTICE.md`).

  Symlinks are hashed by their target string. An entry covers only that exact
  content; once a file changes, a `CR-*.yml` record must cover it.
- **`CR-<NNN>.yml`**: one record per component written after the public history
  began. It names the specification, the implementation sessions and the
  verification results, and lists its paths under `files:`.

## Clean-room components

Components that replace earlier code are rebuilt from a written specification
(behaviour, interfaces and acceptance tests only). The implementer works in an
isolated sandbox with no access to the replaced code, its history or its
authors' notes, and no network access except the model API. Before anything is
accepted, a separate verifier checks the result for similarity to the replaced
code, credentials, personal data and provenance.
