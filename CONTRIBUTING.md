# Contributing to diffwc

Thanks for considering a contribution.

## Dev setup
No dependencies. Clone and run from the repo root:

    python -m diffwc view examples/sample.diffwc
    python -m unittest discover -s tests -t . -v

## Ground rules
- The format is a **superset of unified diff**: a plain `.diff` must always stay
  a valid `.diffwc`. Any format change goes in `SPEC.md` in the same PR.
- The reference implementation (`diffwc/`) stays dependency-free and stdlib-only.
- Add a test for every parser or format change.
- Keep comments in `.diffwc` examples declarative (what + why it is safe), not
  narration.

## Commits
One logical change per PR. Clear, present-tense subject lines.

## Versioning
Two independent numbers:

- **Format version** (`#!diffwc v1`, `FORMAT_VERSION`) changes only when existing
  readers would misread new files.
- **Release version** (`__version__` in `diffwc/__init__.py`, SemVer) covers the
  whole repo: CLI, library and editors. Before 1.0, a minor bump may break the
  CLI or Python API.

To release: bump `__version__` and the version in `.claude-plugin/plugin.json`, move the `Unreleased` notes in `CHANGELOG.md`
under the new version (tests check that all three match), commit, then tag the
commit `vX.Y.Z` and push the tag.
