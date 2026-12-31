# diffwc — macOS viewer

A small native SwiftUI viewer and comment editor for `.diffwc`. Two panes: the diff on the left,
the comments on the right, aligned line for line and scrolling together — the
Xcode "blame" layout.

The viewer is one optional reader. The format stays plain text; nothing about
`.diffwc` depends on this app.

## Requirements

- macOS 13+
- Swift 5.9+ (Xcode 15+)
- Optional, for the AI chat: the `claude` CLI (Claude Code) on your PATH

## Run

    cd editors/macos
    swift run DiffwcViewer ../../examples/sample.diffwc

Omit the path to start empty, then open a file with ⌘O.

## Editing

Click a line's gutter to add a comment, click a comment to edit it, press
Return to commit it, then ⌘S to save. Only `#%` lines change: the diff itself
is written back as it was read.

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
      DocumentStore.swift  file loading, Open panel
      Writer.swift         Document -> .diffwc
      Palette.swift        diff + tag colors
      Highlighter.swift    Ruby syntax colors
      SelectableText.swift selectable diff line
      ContentView.swift    two-pane layout, chat pane
      Chat*.swift, Bridge.swift  AI chat via the claude CLI
      DiffwcViewerApp.swift app entry
