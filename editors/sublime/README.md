# diffwc — Sublime Text package

Syntax highlighting and inline comment cards for `.diffwc` files.

## Install (macOS, Sublime Text 4)
Symlink this folder into your Packages directory:

    ln -s "$(pwd)/editors/sublime" \
      "$HOME/Library/Application Support/Sublime Text/Packages/diffwc"

(For Sublime Text 3 the path is `.../Sublime Text 3/Packages/`.)
Restart Sublime. Opening any `.diffwc` applies the syntax automatically.

## What you get
- **Syntax**: diff lines colored (added / removed / hunk headers), metadata,
  and `#% [tag] ...` comments with the tag highlighted.
- **Command palette** (`diffwc:`):
  - *Toggle comment cards* — fold the raw `#%` lines and show each comment as
    an inline colored card (blame-style). Toggle again to restore.
  - *Fold move hunks* — collapse every hunk tagged `[move]` so you read only
    the substantive changes.
  - *Unfold all* — restore everything.

## Notes
The cards use Sublime phantoms (minihtml). Nothing leaves your machine.
See `../../SPEC.md` for the format.
