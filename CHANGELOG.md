# Changelog

All notable changes to this project are documented here. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.0] - 2026-12-30
### Added
- `.diffwc` format v1 specification (`SPEC.md`).
- Reference implementation (`diffwc/`): parser, validator, terminal renderer,
  and a `stub` generator. Dependency-free, stdlib only.
- CLI: `diffwc view | validate | stub` (also `python -m diffwc`).
- Sublime Text package (`editors/sublime/`): syntax highlighting, inline comment
  cards, and a command to fold `move` hunks.
- Test suite (`tests/`) and GitHub Actions CI.

[Unreleased]: https://github.com/iOSnickSP/diffwc/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/iOSnickSP/diffwc/releases/tag/v0.1.0
