# diffwc — Diff With Comments (format v1)

A plain-text format: a standard **unified diff** plus structured,
machine-writable rationale attached to files, hunks, or individual lines.

Any agent can parse the comments to recover intent, and dropping the comment
lines gives back the original diff byte for byte.

## Why
Code review and agent-to-agent handoff need the *why*, not just the *what*.
`.diffwc` carries the reason next to each change, so a downstream reader —
human or agent — can judge a hunk without re-deriving intent.

Target seam: **dev → agent1 (writes diffwc) → agent2 / reviewer (reads it)**.

A rationale is a **claim by the author of the change**, not evidence. The format
is built so that a tool can settle the mechanical claims and a reader can spend
attention on the rest.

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
- `suggest` — reviewer to author: a proposed change to the element it precedes.
  It answers a rationale and never counts as one
- `note`   — anything else (default for unknown tags)

## Checking claims
`diffwc check` reports each rationale as one of:

- **verified / false** — claims the diff itself can settle, when they annotate a
  hunk:
  - `move`: every block the hunk adds is deleted verbatim, in the same order,
    somewhere in the same diff, and every block it deletes is added. Blank lines
    and trailing whitespace are ignored; re-indentation is not. This proves the
    text moved unchanged, not that it behaves the same in its new scope.
  - `ws`: old and new lines are equal once all whitespace is removed. In
    indentation-sensitive languages such a change can still alter behavior.
- **for the reviewer** — everything else.

It is an error if a hunk has no rationale on itself or any of its lines, if a
file without hunks (rename, mode change, binary) has none, or if a `stub`
placeholder is left unfilled. With `--against`, it is also an error if the
stripped diff differs from the given one: an annotation must not alter the code.

## Compatibility
- `patch` skips comment lines. `git apply` accepts them only before a file
  header; before a hunk or a line it rejects the patch. Strip them first:
  `diffwc strip change.diffwc | git apply`.
- Line counts in `@@` headers describe the diff without its comments.
- A plain `.diff` is a valid `.diffwc` with zero comments.
- A column-0 `#%` never collides with diff content lines (always prefixed by
  space / `+` / `-`) or headers (`diff`, `index`, `@@`, `--- `, `+++ `).

## Parsing (single pass)
Buffer `#%` lines; on the next structural line, attach the buffered comment
and clear it. Track old/new line numbers from each `@@ -o,l +n,l @@`.
While the counts in the `@@` header are not used up, every line is hunk content:
`--- x` there is a deleted `-- x`, not a file header.
See `diffwc/__init__.py` for the reference implementation.

## Conventions for agents
- At least one rationale per hunk.
- Do not edit the diff itself; generate it with `git diff` and only add `#%` lines.
- Say `[risk]` when unsure. A false `move` or `ws` fails the check.
- Tag `move`/`ws`/`doc` so a reviewer can collapse the noise and read only
  `merge` / `inline` / `risk`.
- Comments are declarative and verifiable (what changed + why it is safe),
  not narration.
