# diffwc — Diff With Comments (format v1)

A plain-text format: a standard **unified diff** plus structured,
machine-writable rationale attached to files, hunks, or individual lines.

Any diff tool can still read it (the comments degrade to lines it ignores),
and any agent can parse the comments to recover intent.

## Why
Code review and agent-to-agent handoff need the *why*, not just the *what*.
`.diffwc` carries the reason next to each change, so a downstream reader —
human or agent — can judge a hunk without re-deriving intent.

Target seam: **dev → agent1 (writes diffwc) → agent2 / reviewer (reads it)**.

## File shape
1. Optional magic line: `#!diffwc v1`
2. Optional metadata: `#% key: value` lines (before the first diff).
3. A standard unified diff, interleaved with comment lines.

## Comment lines
A comment starts at column 0 with `#%`:

    #% free text
    #% [tag] text

Consecutive `#%` lines form one multi-line comment. A comment attaches to the
**next structural element**:

| comment placed before | attaches to |
|---|---|
| `diff --git` or `--- ` | the file |
| `@@` | the hunk |
| a `+` / `-` / context line | that line |

## Metadata
Before the first `diff`/`---`, a `#% key: value` line whose value does **not**
start with `[` is metadata. Reserved keys: `title`, `commit`, `author`,
`summary`, `legend`, `base`, `head`.

## Tags
Optional leading `[tag]`. Reserved tags:

- `merge`  — several units folded into one
- `move`   — relocation, behavior unchanged (reviewer may skip)
- `inline` — a helper inlined into its caller
- `doc`    — comment / docstring only
- `ws`     — whitespace only
- `lint`   — formatter / linter directive
- `risk`   — needs attention: a behavior change or a trade-off
- `note`   — anything else (default for unknown tags)

## Compatibility
- A plain `.diff` is a valid `.diffwc` with zero comments.
- A column-0 `#%` never collides with diff content lines (always prefixed by
  space / `+` / `-`) or headers (`diff`, `index`, `@@`, `--- `, `+++ `).

## Parsing (single pass)
Buffer `#%` lines; on the next structural line, attach the buffered comment
and clear it. Track old/new line numbers from each `@@ -o,l +n,l @@`.
See `tools/diffwc.py` for the reference implementation.

## Conventions for agents
- At least one rationale per hunk.
- Tag `move`/`ws`/`doc` so a reviewer can collapse the noise and read only
  `merge` / `inline` / `risk`.
- Comments are declarative and verifiable (what changed + why it is safe),
  not narration.
