# Changelog

All notable changes to this project are documented here. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.5.0] - 2026-12-31
### Added
- macOS viewer: a file list with the number of risks in each file, and N / P to
  walk through the risks.
- macOS viewer: an overview with the full summary, `base`, `head`, `legend` and
  the number of comments per tag.
- macOS viewer: open files from Finder, with `open -a`, by drag and drop, and from
  Open Recent; Save As.
- macOS viewer: follows changes that other programs make to the open file.

### Changed
- macOS viewer: comments are shown next to the code at full width instead of in a
  narrow column. Long ones are shortened, except `risk` and `suggest`.
- macOS viewer: comments are edited in a multi-line field, opened by a double
  click or the pencil.

### Fixed
- macOS viewer: saving no longer silently overwrites changes made by another
  program, and opening another file or quitting asks about unsaved edits.
- macOS viewer: saving in the middle of an edit now includes the text being typed.
- macOS viewer: a comment that was added and left empty is no longer saved.
- macOS viewer: files in a diff without `diff --git` lines now have a header.

## [0.4.0] - 2026-12-31
### Added
- Claude Code plugin with a `diffwc` skill: write a checked `.diffwc` for a change,
  or review one.

### Changed
- The README recommends `uv tool install` or `pipx` over a global `pip install`.

## [0.3.0] - 2026-12-31
### Added
- `diffwc check`: requires a rationale for every hunk, verifies `move` and `ws`
  claims against the diff, and lists the claims left for the reviewer. With
  `--against` it also fails if the diff itself was altered.
- `diffwc strip`: the plain diff, byte for byte.
- Project logo, app icon, and `editors/macos/make-app.sh`, which builds a local
  `diffwc.app`.
- `suggest` tag, for a reviewer's proposal back to the author. Older readers show
  it as `note`, so the format stays v1.

### Changed
- `validate` now rejects hunks whose line counts do not match their header, and
  comments that attach to nothing. It accepts renames and other files without
  hunks; `check` requires a rationale for those.
- The macOS viewer offers only the tags defined in the spec, and keeps a separate
  AI chat thread for each file.

### Fixed
- Deleted lines starting with `-- ` (SQL, Lua) were taken for file headers and
  dropped.
- Plain multi-file diffs without `diff --git` lines were merged into one file.
- The docs claimed every diff tool ignores the comments; `git apply` does not.
- `examples/sample.diffwc` was not a valid patch, and its `move` claim was false.

## [0.2.0] - 2026-12-31
### Added
- Native macOS viewer (`editors/macos/`): diff and comments side by side,
  comment editing, clickable `line:N` / `file:N` references, and an experimental
  AI chat that runs the local `claude` CLI.
- `diffwc --version`, plus `diffwc.__version__` and `diffwc.FORMAT_VERSION`.
- Sublime Text screenshot in the README.
- CI job that builds and tests the macOS viewer.

### Changed
- The package version now has a single source, `diffwc/__init__.py`.

The format is unchanged (v1).

## [0.1.0] - 2026-12-30
### Added
- `.diffwc` format v1 specification (`SPEC.md`).
- Reference implementation (`diffwc/`): parser, validator, terminal renderer,
  and a `stub` generator. Dependency-free, stdlib only.
- CLI: `diffwc view | validate | stub` (also `python -m diffwc`).
- Sublime Text package (`editors/sublime/`): syntax highlighting, inline comment
  cards, and a command to fold `move` hunks.
- Test suite (`tests/`) and GitHub Actions CI.

[Unreleased]: https://github.com/iOSnickSP/diffwc/compare/v0.5.0...HEAD
[0.5.0]: https://github.com/iOSnickSP/diffwc/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/iOSnickSP/diffwc/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/iOSnickSP/diffwc/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/iOSnickSP/diffwc/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/iOSnickSP/diffwc/releases/tag/v0.1.0
