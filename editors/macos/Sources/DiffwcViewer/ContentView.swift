import SwiftUI
import AppKit

func linkifyComment(_ text: String, defaultFile: String?) -> AttributedString {
    var result = AttributedString("")
    let parts = text.components(separatedBy: " ")
    for (i, tok) in parts.enumerated() {
        if i > 0 { result += AttributedString(" ") }
        if let (n, f) = parseLineRef(tok, defaultFile: defaultFile) {
            var a = AttributedString(tok)
            var comps = URLComponents()
            comps.scheme = "diffwc"
            comps.host = "line"
            comps.queryItems = [
                URLQueryItem(name: "n", value: String(n)),
                URLQueryItem(name: "f", value: f ?? "")
            ]
            a.link = comps.url
            a.underlineStyle = .single
            result += a
        } else {
            result += AttributedString(tok)
        }
    }
    return result
}

func parseLineRef(_ raw: String, defaultFile: String?) -> (Int, String?)? {
    var s = raw
    while let first = s.first, "([{\"'".contains(first) { s.removeFirst() }
    while let last = s.last, ".,;:)]}\"'".contains(last) { s.removeLast() }
    guard let colon = s.lastIndex(of: ":") else { return nil }
    let left = String(s[..<colon])
    let right = String(s[s.index(after: colon)...])
    guard !right.isEmpty, let n = Int(right) else { return nil }
    if left == "line" || left == "L" { return (n, defaultFile) }
    if left.contains(".") || left.contains("/") { return (n, left) }
    return nil
}

func assistantAttributed(_ s: String) -> AttributedString {
    let opts = AttributedString.MarkdownParsingOptions(
        interpretedSyntax: .inlineOnlyPreservingWhitespace,
        failurePolicy: .returnPartiallyParsedIfPossible
    )
    return (try? AttributedString(markdown: s, options: opts)) ?? AttributedString(s)
}

struct ContentView: View {
    @ObservedObject var store: DocumentStore
    @ObservedObject var chat: ChatModel
    @State private var chatHeight: CGFloat = 260

    var body: some View {
        VStack(spacing: 0) {
            HeaderBar(doc: store.document, filename: store.filename, isDirty: store.isDirty, chat: chat)
            Divider()
            if let doc = store.document {
                DiffPane(doc: doc, store: store, chat: chat)
                    .frame(maxHeight: .infinity)
            } else {
                EmptyState(store: store)
            }
            if chat.open {
                ResizeHandle(height: $chatHeight)
                ChatPane(chat: chat).frame(height: chatHeight)
            }
        }
        .onChange(of: store.path) { _ in chat.refreshThread() }
        .onAppear {
            chat.refreshThread()
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
            DispatchQueue.main.async { NSApp.windows.first?.makeKeyAndOrderFront(nil) }
        }
    }
}

struct HeaderBar: View {
    let doc: Document?
    let filename: String
    let isDirty: Bool
    @ObservedObject var chat: ChatModel

    private var title: String {
        if let t = doc?.metaValue("title") { return t }
        return filename.isEmpty ? "diffwc" : filename
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title).font(.headline)
            if let s = doc?.metaValue("summary") {
                Text(s).font(.subheadline).foregroundColor(.secondary).lineLimit(1)
            }
            Spacer()
            if !filename.isEmpty {
                Text(isDirty ? "\(filename) •" : filename)
                    .font(.caption)
                    .foregroundColor(isDirty ? .orange : .secondary)
            }
            Button { chat.open.toggle() } label: {
                Label("AI", systemImage: "bubble.left.and.bubble.right")
            }
            .keyboardShortcut("j", modifiers: .command)
            .help("Toggle AI chat (⌘J)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

struct EmptyState: View {
    @ObservedObject var store: DocumentStore

    var body: some View {
        VStack(spacing: 12) {
            Text("diffwc viewer").font(.title2)
            Text("Open a .diffwc file: diff on the left, comments on the right.")
                .foregroundColor(.secondary)
            Button("Open…  ⌘O") { store.openPanel() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct DiffPane: View {
    let doc: Document
    @ObservedObject var store: DocumentStore
    @ObservedObject var chat: ChatModel
    @State private var highlightID: UUID?

    var body: some View {
        GeometryReader { geo in
            let cw = min(max(geo.size.width * 0.34, 240), 460)
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(doc.rows.filter { $0.kind != .meta || !$0.comments.isEmpty }) { row in
                            Group {
                                if row.kind == .fileHeader {
                                    FileHeaderRow(row: row, commentWidth: cw, store: store)
                                } else {
                                    DiffRowView(row: row, commentWidth: cw, store: store, chat: chat, isHighlighted: row.id == highlightID)
                                }
                            }
                            .id(row.id)
                        }
                    }
                }
                .environment(\.openURL, OpenURLAction { url in
                    if url.scheme == "diffwc" {
                        handleJump(url, proxy: proxy)
                        return .handled
                    }
                    return .systemAction
                })
            }
        }
    }

    private func handleJump(_ url: URL, proxy: ScrollViewProxy) {
        guard url.host == "line",
              let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        let nStr = comps.queryItems?.first(where: { $0.name == "n" })?.value
        let fRaw = comps.queryItems?.first(where: { $0.name == "f" })?.value
        let f = (fRaw?.isEmpty ?? true) ? nil : fRaw
        guard let nStr = nStr, let n = Int(nStr), let id = store.rowID(forLine: n, file: f) else { return }
        withAnimation { proxy.scrollTo(id, anchor: .center) }
        highlightID = id
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            if highlightID == id { highlightID = nil }
        }
    }
}

struct GutterCell: View {
    let oldLine: Int?
    let newLine: Int?

    var body: some View {
        HStack(spacing: 2) {
            Text(oldLine.map(String.init) ?? "").frame(width: 32, alignment: .trailing)
            Text(newLine.map(String.init) ?? "").frame(width: 32, alignment: .trailing)
        }
        .font(.system(.caption2, design: .monospaced))
        .foregroundColor(.secondary.opacity(0.7))
        .padding(.leading, 4)
        .padding(.trailing, 6)
        .frame(minHeight: 18)
    }
}

struct DiffRowView: View {
    let row: Row
    let commentWidth: CGFloat
    @ObservedObject var store: DocumentStore
    @ObservedObject var chat: ChatModel
    let isHighlighted: Bool

    private var selectionShown: Binding<Bool> {
        Binding(
            get: { store.activeSelection?.rowID == row.id },
            set: { if !$0 { store.clearSelection(forRow: row.id) } }
        )
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            GutterCell(oldLine: row.oldLine, newLine: row.newLine)
                .background(Color.gray.opacity(0.07))
                .contentShape(Rectangle())
                .onTapGesture { store.addComment(toRow: row.id) }
                .help("Add comment to this line")

            SelectableText(
                attributed: Highlighter.attributed(
                    row.text.isEmpty ? " " : row.text,
                    kind: row.kind,
                    file: row.file,
                    font: NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
                ),
                onSelect: { sel, s, e in store.setSelection(rowID: row.id, text: sel, start: s, end: e) },
                onClear: { store.clearSelection(forRow: row.id) }
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 1)
            .popover(isPresented: selectionShown, arrowEdge: .bottom) {
                SelectionActions(rowID: row.id, store: store, chat: chat)
            }

            Divider()

            CommentCell(row: row, store: store)
                .frame(width: commentWidth, alignment: .topLeading)
        }
        .background(isHighlighted ? Color.yellow.opacity(0.28) : Palette.diffBackground(row.kind))
    }
}

struct FileHeaderRow: View {
    let row: Row
    let commentWidth: CGFloat
    @ObservedObject var store: DocumentStore

    private var displayName: String {
        let t = row.text
        if let r = t.range(of: " b/") { return String(t[r.upperBound...]) }
        return row.file ?? t
    }

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color.primary.opacity(0.22))
                .frame(height: 1)
            HStack(alignment: .top, spacing: 0) {
                HStack(spacing: 7) {
                    Image(systemName: "doc.text")
                        .foregroundColor(.secondary)
                    Text(displayName)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                }
                .font(.system(.callout, design: .monospaced))
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { store.addComment(toRow: row.id) }

                Divider()

                CommentCell(row: row, store: store)
                    .frame(width: commentWidth, alignment: .topLeading)
            }
            .background(Color.secondary.opacity(0.12))
        }
    }
}

struct SelectionActions: View {
    let rowID: UUID
    @ObservedObject var store: DocumentStore
    @ObservedObject var chat: ChatModel

    var body: some View {
        let sel = store.activeSelection
        let row = store.row(rowID)
        VStack(alignment: .leading, spacing: 8) {
            Text("`\(sel?.text ?? "")`")
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.secondary)
                .lineLimit(2)
                .frame(maxWidth: 320, alignment: .leading)
            HStack(spacing: 8) {
                Button {
                    chat.askAbout(snippet: sel?.text ?? "", file: row?.file, line: row?.newLine ?? row?.oldLine)
                    store.clearSelection(forRow: rowID)
                } label: { Label("Ask AI", systemImage: "sparkles") }

                Button {
                    store.addComment(toRow: rowID, tag: "note", text: "")
                    store.clearSelection(forRow: rowID)
                } label: { Label("Comment", systemImage: "text.bubble") }

                Button {
                    store.addComment(toRow: rowID, tag: "suggest", text: sel?.text ?? "")
                    store.clearSelection(forRow: rowID)
                } label: { Label("Suggest", systemImage: "pencil.and.outline") }
            }
        }
        .padding(10)
    }
}

struct CommentCell: View {
    let row: Row
    @ObservedObject var store: DocumentStore

    var body: some View {
        if row.comments.isEmpty {
            Color.clear.frame(maxWidth: .infinity, minHeight: 1)
        } else {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(row.comments) { c in
                    CommentRowView(rowID: row.id, comment: c, file: row.file, store: store)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 2)
            .padding(.horizontal, 8)
        }
    }
}

struct CommentRowView: View {
    let rowID: UUID
    let comment: Comment
    let file: String?
    @ObservedObject var store: DocumentStore
    @State private var draft: String = ""
    @FocusState private var focused: Bool

    private var isEditing: Bool { store.editingCommentID == comment.id }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Menu {
                ForEach(Palette.allTags, id: \.self) { t in
                    Button(t) {
                        store.updateComment(rowID: rowID, commentID: comment.id, tag: t, text: isEditing ? draft : comment.text)
                    }
                }
            } label: {
                Text("[\(comment.tag)]")
                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                    .foregroundColor(Palette.tagColor(comment.tag))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            if isEditing {
                TextField("comment…", text: $draft)
                    .textFieldStyle(.plain)
                    .font(.system(.caption, design: .monospaced))
                    .focused($focused)
                    .onAppear { draft = comment.text; focused = true }
                    .onSubmit { save(); store.editingCommentID = nil }
                    .onChange(of: focused) { f in if !f { save() } }
                Button {
                    store.deleteComment(rowID: rowID, commentID: comment.id)
                    store.editingCommentID = nil
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.plain)
                .foregroundColor(.secondary)
            } else {
                Text(linkifyComment(comment.text.isEmpty ? "(empty)" : comment.text, defaultFile: file))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(comment.text.isEmpty ? .secondary : .primary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .onTapGesture { store.editingCommentID = comment.id }
            }
        }
    }

    private func save() {
        if draft != comment.text {
            store.updateComment(rowID: rowID, commentID: comment.id, tag: comment.tag, text: draft)
        }
    }
}

struct ResizeHandle: View {
    @Binding var height: CGFloat
    @State private var start: CGFloat?

    var body: some View {
        ZStack {
            Rectangle().fill(Color.gray.opacity(0.12)).frame(height: 8)
            RoundedRectangle(cornerRadius: 2).fill(Color.gray.opacity(0.5)).frame(width: 36, height: 3)
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture()
                .onChanged { v in
                    if start == nil { start = height }
                    height = min(max((start ?? height) - v.translation.height, 140), 760)
                }
                .onEnded { _ in start = nil }
        )
        .onHover { inside in
            if inside { NSCursor.resizeUpDown.push() } else { NSCursor.pop() }
        }
    }
}

struct ChatPane: View {
    @ObservedObject var chat: ChatModel

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(chat.messages) { m in
                            MessageView(message: m).id(m.id)
                        }
                        if chat.busy {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text(chat.queued > 0 ? "thinking… (\(chat.queued) queued)" : "thinking…")
                                    .font(.caption).foregroundColor(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(8)
                }
                .onChange(of: chat.messages.count) { _ in
                    if let last = chat.messages.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }
            Divider()
            HStack(spacing: 6) {
                TextField("Ask the AI about this diff…", text: $chat.input, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(1...4)
                    .onSubmit { chat.send() }
                Button("Send") { chat.send() }
                    .disabled(chat.input.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(8)
        }
    }
}

struct MessageView: View {
    let message: ChatMessage

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(message.role == .user ? "you" : "ai")
                .font(.caption2)
                .foregroundColor(.secondary)
            Group {
                if message.role == .assistant {
                    Text(assistantAttributed(message.text))
                } else {
                    Text(message.text)
                }
            }
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            .background(message.role == .user ? Color.blue.opacity(0.10) : Color.gray.opacity(0.12))
            .cornerRadius(6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
