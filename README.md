<img src="docs/logo.svg" alt="" width="120">

# diffwc

> Diff with comments — a unified diff that carries the *why* of each change, and
> a checker that tells you which of those reasons are provably true.

[![CI](https://github.com/iOSnickSP/diffwc/actions/workflows/ci.yml/badge.svg)](https://github.com/iOSnickSP/diffwc/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Python](https://img.shields.io/badge/python-3.8%2B-blue.svg)](https://www.python.org/)

A `.diffwc` file is an ordinary unified diff with structured, machine-writable
rationale attached to any file, hunk, or line, in column-0 `#%` lines. The agent
that wrote the change writes the reasons; `diffwc check` verifies what a machine
can verify, and the reviewer reads the rest.

## Preview

The Sublime Text package renders each comment as an inline card above the line,
hunk, or file it annotates, colored by tag:

![diffwc in Sublime Text — comments as inline cards](docs/sublime-cards.png)

## Why

Code review and agent-to-agent handoff need intent, not just the delta. diffwc
targets the seam **dev → agent1 → agent2 / reviewer**: one side writes the diff
and the reasons, the other reads them without re-deriving intent.

An agent's explanation is a claim, not evidence: it comes from the same author as
the code, and a confident wrong reason misleads a reviewer. So diffwc checks it:

    $ git diff | diffwc check change.diffwc --against -
    FAILED    src/a.py:23  [move] Relocate f; body unchanged. -- not a pure move: ...
    review    src/a.py:7  [risk] A discount above 100% now gives 0.
    verified  src/b.py:4  [ws] Reindent.
    FAIL: 0 error(s), 1 false claim(s), 1 verified, 1 for the reviewer

### Where it fits
Many tools let a human comment on an agent's diff and send the comments back.
diffwc is not another review UI. It is the file that goes the other way: from
the author of the change to whoever reviews it, readable without any particular
tool, agent or forge, and usable as a CI gate.

## Features

- Plain text, a strict **superset of unified diff** (any `.diff` is already valid).
- Per-file / per-hunk / per-line comments with a small tag vocabulary:
  `merge`, `move`, `inline`, `doc`, `ws`, `lint`, `risk`, `suggest`, `note`.
- `check`: every hunk explained, the diff unaltered, `move` and `ws` claims true.
- Dependency-free reference parser + CLI: terminal renderer, validator,
  checker, and a stub generator.
- Sublime Text package: syntax highlighting, inline comment cards, and a command
  to fold `move` hunks so you read only the substantive changes.

## Install

    uv tool install git+https://github.com/iOSnickSP/diffwc

`pipx install` works the same way, and so does plain `pip install` inside a
virtual environment.

Or run straight from a clone (no dependencies):

    git clone https://github.com/iOSnickSP/diffwc
    cd diffwc
    python -m diffwc view examples/sample.diffwc

## Usage

    diffwc view examples/sample.diffwc        # colored terminal render
    diffwc validate change.diffwc             # structural check
    diffwc --version                          # tool version and format version
    git diff | diffwc stub > change.diffwc    # skeleton to fill with rationale
    git diff | diffwc check change.diffwc --against -   # verify the filled file
    diffwc strip change.diffwc | git apply    # back to a plain patch

(`python -m diffwc ...` works without installing.)

## Claude Code

The repository is also a Claude Code plugin. Its skill teaches the agent to write
a `.diffwc` for its own change, run `diffwc check` before handing it over, and
review the files others wrote:

    /plugin marketplace add iOSnickSP/diffwc
    /plugin install diffwc@diffwc

Then ask for "a diffwc of this change", or run `/diffwc:diffwc`.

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
- **macOS viewer** — [`editors/macos/`](editors/macos/) (native SwiftUI: comments
  next to the code, a file list with risk counts, N / P to walk the risks,
  comment editing, optional Claude Code chat;
  `swift run DiffwcViewer file.diffwc`).

## Project layout

    SPEC.md             format v1
    diffwc/             reference parser + CLI (stdlib only)
    examples/           synthetic samples
    skills/diffwc/      Claude Code skill (plugin manifest in .claude-plugin/)
    editors/sublime/    Sublime Text package
    editors/macos/      native SwiftUI viewer
    tests/              unittest suite

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) and the [Code of Conduct](CODE_OF_CONDUCT.md).
Issues and pull requests are welcome.

## License

[MIT](LICENSE) © Sergei Vikhlyaev
