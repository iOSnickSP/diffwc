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
