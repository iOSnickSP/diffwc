import SwiftUI

struct CommentList: View {
    let row: Row
    @ObservedObject var store: DocumentStore

    var body: some View {
        if !row.comments.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(row.comments) { c in
                    CommentCard(row: row, comment: c, store: store)
                }
            }
            .padding(.leading, 74)  // the width of the line-number gutter
            .padding(.trailing, 12)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct CommentCard: View {
    let row: Row
    let comment: Comment
    @ObservedObject var store: DocumentStore
    @State private var hovering = false

    private var color: Color { Palette.tagColor(comment.tag) }

    // Risks and suggestions are always open: they are what the reviewer came for.
    static func isCollapsible(_ c: Comment) -> Bool {
        guard !["risk", "suggest"].contains(c.tag.lowercased()) else { return false }
        // About four lines at full width, so that "Show more" always has more to show.
        return c.text.count > 420 || c.text.filter { $0 == "\n" }.count > 3
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            tagMenu
            if let draft = store.draft, draft.commentID == comment.id {
                CommentEditor(draft: draft, store: store)
            } else {
                text
                editButton
            }
        }
        .padding(.vertical, 6)
        .padding(.leading, 11)
        .padding(.trailing, 8)
        .frame(maxWidth: 900, alignment: .leading)
        .background(color.opacity(comment.isRisk ? 0.13 : 0.07))
        .overlay(alignment: .leading) { Rectangle().fill(color).frame(width: 3) }
        .overlay {
            if store.cursor == row.id && comment.isRisk {
                RoundedRectangle(cornerRadius: 4).stroke(color, lineWidth: 1.5)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .onHover { hovering = $0 }
        .contextMenu {
            Button("Edit") { edit() }
            Button("Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(comment.text, forType: .string)
            }
            Divider()
            Button("Delete") { store.deleteComment(rowID: row.id, commentID: comment.id) }
        }
    }

    private var tagMenu: some View {
        Menu {
            ForEach(Palette.allTags, id: \.self) { t in
                Button(t) { store.setTag(t, rowID: row.id, commentID: comment.id) }
            }
        } label: {
            Text(comment.tag)
                .font(.system(.caption, design: .monospaced).weight(.semibold))
                .foregroundColor(color)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Change the tag")
    }

    private var text: some View {
        let collapsible = Self.isCollapsible(comment)
        let expanded = store.expandedComments.contains(comment.id)
        return VStack(alignment: .leading, spacing: 3) {
            Text(linkifyComment(comment.text, defaultFile: row.file))
                .font(.callout)
                .lineLimit(collapsible && !expanded ? 3 : nil)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(CommentMarker(rowID: row.id, commentID: comment.id))
            if collapsible {
                Button(expanded ? "Show less" : "Show more") {
                    if expanded { store.expandedComments.remove(comment.id) }
                    else { store.expandedComments.insert(comment.id) }
                }
                .buttonStyle(.link)
                .font(.caption)
            }
        }
    }

    private var editButton: some View {
        Button { edit() } label: { Image(systemName: "pencil") }
            .buttonStyle(.plain)
            .foregroundColor(.secondary)
            .opacity(hovering ? 1 : 0.4)
            .help("Edit (or double-click the text)")
            .accessibilityLabel("Edit comment")
    }

    private func edit() { store.beginEditing(rowID: row.id, commentID: comment.id) }
}

// Selectable text swallows taps, so the window handles the double click. This
// invisible view behind the text tells it which comment was hit.
struct CommentMarker: NSViewRepresentable {
    let rowID: Int
    let commentID: UUID

    final class MarkerView: NSView {
        var rowID = 0
        var commentID = UUID()
    }

    func makeNSView(context: Context) -> MarkerView { MarkerView() }

    func updateNSView(_ view: MarkerView, context: Context) {
        view.rowID = rowID
        view.commentID = commentID
    }

    static func find(at point: NSPoint, in view: NSView) -> MarkerView? {
        if let m = view as? MarkerView {
            return m.visibleRect.contains(m.convert(point, from: nil)) ? m : nil
        }
        for sub in view.subviews where !sub.isHidden {
            if let m = find(at: point, in: sub) { return m }
        }
        return nil
    }
}

struct CommentEditor: View {
    @ObservedObject var draft: Draft
    @ObservedObject var store: DocumentStore
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // The hidden text gives the editor the height of its content.
            Text(draft.text + "\n")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .topLeading)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .opacity(0)
                .accessibilityHidden(true)
                .overlay {
                    TextEditor(text: $draft.text)
                        .font(.callout)
                        .scrollContentBackground(.hidden)
                        .padding(.vertical, 4)
                        .focused($focused)
                }
                .background(RoundedRectangle(cornerRadius: 4).fill(Color(nsColor: .textBackgroundColor)))
            HStack(spacing: 8) {
                Button("Done") { store.finishEditing() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .help("Keep the text (⌘↩)")
                Button("Cancel") { store.cancelEditing() }
                    .keyboardShortcut(.cancelAction)
                    .help("Undo this edit (Esc)")
                Spacer()
                Button { store.deleteComment(rowID: draft.rowID, commentID: draft.commentID) } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.plain)
                .foregroundColor(.secondary)
                .accessibilityLabel("Delete comment")
            }
            .controlSize(.small)
        }
        .onAppear { DispatchQueue.main.async { focused = true } }
    }
}
