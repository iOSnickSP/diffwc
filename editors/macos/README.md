# diffwc — macOS viewer

A small native SwiftUI viewer and comment editor for `.diffwc`. The summary comes
first, each comment sits next to the code it explains, and the file list shows
where the risks are.

The viewer is one optional reader. The format stays plain text; nothing about
`.diffwc` depends on this app.

## Requirements

- macOS 13+
- Swift 5.9+ (Xcode 15+)
- Optional, for the AI chat: the `claude` CLI (Claude Code) on your PATH

## Run

    cd editors/macos
    swift run DiffwcViewer ../../examples/sample.diffwc

Omit the path to start empty, then open a file with ⌘O or drop it on the window.
With the app bundle (below), double-click a `.diffwc` in Finder, or:

    open -a build/diffwc.app ../../examples/sample.diffwc

## Reading

- **N** / **P** (or ⌘] / ⌘[) go to the next and previous `risk`.
- Click a file in the list to jump to it. The red number counts its risks.
- Long comments are shortened to three lines, except `risk` and `suggest`.

## Editing

Click a line's gutter, or a file name, to add a comment. Double-click a comment
or use its pencil to edit it. Return starts a new line, ⌘↩ keeps the text, Esc
drops the edit, and ⌘S saves the file. Only `#%` lines change: the diff itself is
written back as it was read.

The viewer follows the file. If another program changes it, the new version
appears by itself, unless you have unsaved edits: then they stay, and saving asks
before it overwrites anything.

## AI chat (experimental)

⌘J opens a chat that runs your local `claude` CLI in the folder of the open
file. Nothing is sent until you submit a prompt; prompts, and whatever files
Claude reads to answer them, then go to Anthropic under your own account.
The app pre-approves only the `Read` tool, but your own Claude Code permission
settings still apply. Each file has its own thread; the ids are stored in
`.diffwc-session/` next to it.

## Tests

    swift test

## Standalone binary

    swift build -c release
    .build/release/DiffwcViewer path/to/change.diffwc

## App bundle

    ./make-app.sh

This builds `build/diffwc.app`, with the icon, for use on your own Mac. It is
signed ad hoc, not notarized.

## Layout

    Sources/DiffwcViewer/
      Model.swift          Row / Comment / Document
      Parser.swift         .diffwc -> Document
      DocumentStore.swift  open, save, edit, follow the file, navigate
      Prompts.swift        the questions asked before edits are lost
      Writer.swift         Document -> .diffwc
      Palette.swift        diff + tag colors
      Highlighter.swift    Ruby syntax colors
      SelectableText.swift selectable diff line
      ContentView.swift    window layout, diff rows, chat pane
      HeaderViews.swift    header, overview, file list
      CommentViews.swift   comment cards and their editor
      Chat*.swift, Bridge.swift  AI chat via the claude CLI
      DiffwcViewerApp.swift app entry
