# diffwc

> Diff with comments — a unified-diff superset that carries the *why* of each change.

[![CI](https://github.com/iOSnickSP/diffwc/actions/workflows/ci.yml/badge.svg)](https://github.com/iOSnickSP/diffwc/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Python](https://img.shields.io/badge/python-3.8%2B-blue.svg)](https://www.python.org/)

A `.diffwc` file is an ordinary unified diff with structured, machine-writable
rationale attached to any file, hunk, or line. Every diff tool still reads it —
the comments are column-0 `#%` lines it ignores — while an agent or a reviewer
parses them to recover intent.

## Preview

The Sublime Text package renders each comment as an inline card above the line,
hunk, or file it annotates, colored by tag:

![diffwc in Sublime Text — comments as inline cards](docs/sublime-cards.png)

## Why

Code review and agent-to-agent handoff need intent, not just the delta. diffwc
targets the seam **dev → agent1 → agent2 / reviewer**: one side writes the diff
and the reasons, the other reads them without re-deriving intent.

## Features

- Plain text, a strict **superset of unified diff** (any `.diff` is already valid).
- Per-file / per-hunk / per-line comments with a small tag vocabulary:
  `merge`, `move`, `inline`, `doc`, `ws`, `lint`, `risk`, `note`.
- Dependency-free reference parser + CLI: terminal renderer, validator, and a
  stub generator.
- Sublime Text package: syntax highlighting, inline comment cards, and a command
  to fold `move` hunks so you read only the substantive changes.

## Install

    pip install git+https://github.com/iOSnickSP/diffwc

Or run straight from a clone (no dependencies):

    git clone https://github.com/iOSnickSP/diffwc
    cd diffwc
    python -m diffwc view examples/sample.diffwc

## Usage

    diffwc view examples/sample.diffwc        # colored terminal render
    diffwc validate change.diffwc             # structural check
    diffwc --version                          # tool version and format version
    git diff | diffwc stub > change.diffwc    # skeleton to fill with rationale

(`python -m diffwc ...` works without installing.)

## Format

A one-minute look:

    #!diffwc v1
    #% title: split price calculation
    #% [move] relocated next to its only caller; body unchanged.
    @@ -25,6 +23,9 @@
    +def apply_coupon(total, code):
    +    return total - COUPONS.get(code, 0)

Comments attach to the **next** element: before `@@` annotates the hunk, before
a `+`/`-` line annotates that line, before `diff --git` annotates the file.
Full spec: [SPEC.md](SPEC.md).

## Editors

- **Sublime Text** — [`editors/sublime/`](editors/sublime/) (syntax highlighting
  and inline comment cards; install by symlinking into your Packages directory).
- **macOS viewer** — [`editors/macos/`](editors/macos/) (native SwiftUI, two-pane
  diff + comments in the Xcode "blame" layout, comment editing, experimental AI
  chat; `swift run DiffwcViewer file.diffwc`).

## Project layout

    SPEC.md             format v1
    diffwc/             reference parser + CLI (stdlib only)
    examples/           synthetic samples
    editors/sublime/    Sublime Text package
    editors/macos/      native SwiftUI viewer
    tests/              unittest suite

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) and the [Code of Conduct](CODE_OF_CONDUCT.md).
Issues and pull requests are welcome.

## License

[MIT](LICENSE) © Sergei Vikhlyaev
