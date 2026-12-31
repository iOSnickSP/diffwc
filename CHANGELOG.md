# Changelog

All notable changes to this project are documented here. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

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

[Unreleased]: https://github.com/iOSnickSP/diffwc/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/iOSnickSP/diffwc/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/iOSnickSP/diffwc/releases/tag/v0.1.0
