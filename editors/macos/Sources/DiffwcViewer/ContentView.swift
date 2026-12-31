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
    @State private var showFiles = true

    var body: some View {
        VStack(spacing: 0) {
            HeaderBar(store: store, chat: chat, showFiles: $showFiles)
            Divider()
            if store.changedOnDisk {
                DiskChangeBanner(store: store)
                Divider()
            }
            if let doc = store.document {
                HSplitView {
                    if showFiles {
                        FileSidebar(store: store)
                            .frame(minWidth: 240, idealWidth: 280, maxWidth: 420, maxHeight: .infinity)
                    }
                    DiffPane(doc: doc, store: store, chat: chat)
                        .frame(minWidth: 480, maxWidth: .infinity, maxHeight: .infinity)
                        .layoutPriority(1)
                }
                .frame(maxHeight: .infinity)
            } else {
                EmptyState(store: store)
            }
            if chat.open {
                ResizeHandle(height: $chatHeight)
                ChatPane(chat: chat).frame(height: chatHeight)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            guard let p = providers.first else { return false }
            _ = p.loadObject(ofClass: URL.self) { url, _ in
                guard let url = url, url.isFileURL else { return }
                DispatchQueue.main.async { store.open(path: url.path) }
            }
            return true
        }
        .onChange(of: store.path) { _ in chat.refreshThread() }
        .onAppear { chat.refreshThread() }
    }
}

struct EmptyState: View {
    @ObservedObject var store: DocumentStore

    var body: some View {
        VStack(spacing: 12) {
            Text("diffwc viewer").font(.title2)
            Text("Open a .diffwc file, or drop one here.")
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
    @State private var highlightID: Int?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    OverviewView(doc: doc, store: store)
                    ForEach(store.visibleRows) { row in
                        Group {
                            if row.kind == .fileHeader || row.kind == .meta {
                                FileHeaderRow(row: row, store: store)
                            } else {
                                DiffRowView(row: row, store: store, chat: chat, isHighlighted: row.id == highlightID)
                            }
                        }
                        .id(row.id)
                    }
                }
            }
            .environment(\.openURL, OpenURLAction { url in
                if url.scheme == "diffwc" {
                    handleJump(url)
                    return .handled
                }
                return .systemAction
            })
            .onChange(of: store.scrollRequest) { request in
                if let r = request { scroll(to: r, proxy: proxy) }
            }
        }
    }

    private func scroll(to request: ScrollRequest, proxy: ScrollViewProxy) {
        let anchor: UnitPoint = request.toTop ? .top : .center
        proxy.scrollTo(request.rowID, anchor: anchor)
        // Rows get their real height only once they are on screen, so a long jump
        // can land beside its target. The second call corrects that.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            if store.scrollRequest == request { proxy.scrollTo(request.rowID, anchor: anchor) }
        }
        highlightID = request.rowID
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            if store.scrollRequest == request { highlightID = nil }
        }
    }

    private func handleJump(_ url: URL) {
        guard url.host == "line",
              let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        let nStr = comps.queryItems?.first(where: { $0.name == "n" })?.value
        let fRaw = comps.queryItems?.first(where: { $0.name == "f" })?.value
        let f = (fRaw?.isEmpty ?? true) ? nil : fRaw
        guard let nStr = nStr, let n = Int(nStr), let id = store.rowID(forLine: n, file: f) else { return }
        store.jump(to: id)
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
    @ObservedObject var store: DocumentStore
    @ObservedObject var chat: ChatModel
    let isHighlighted: Bool

    private var selectionShown: Binding<Bool> {
        Binding(
            get: { store.activeSelection?.rowID == row.id },
            set: { if !$0 { store.clearSelection(forRow: row.id) } }
        )
    }

    // A hunk's comments go under its "@@" line, a line's comments above the line.
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if row.kind == .hunk {
                line
                CommentList(row: row, store: store)
            } else {
                CommentList(row: row, store: store)
                line
            }
        }
    }

    private var line: some View {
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
        }
        .background(isHighlighted ? Color.yellow.opacity(0.28) : Palette.diffBackground(row.kind))
    }
}

struct FileHeaderRow: View {
    let row: Row
    @ObservedObject var store: DocumentStore

    // Nil for a header line that is on screen only because it has comments.
    private var path: String? { store.files.first(where: { $0.id == row.id })?.path }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let path = path {
                Rectangle()
                    .fill(Color.primary.opacity(0.22))
                    .frame(height: 1)
                HStack(spacing: 7) {
                    Image(systemName: "doc.text")
                        .foregroundColor(.secondary)
                    Text(path)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(path)
                    Spacer(minLength: 0)
                }
                .font(.system(.callout, design: .monospaced))
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.secondary.opacity(0.12))
                .contentShape(Rectangle())
                .onTapGesture { store.addComment(toRow: row.id) }
                .help("Add comment to this file")
            }
            CommentList(row: row, store: store)
        }
    }
}

struct SelectionActions: View {
    let rowID: Int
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
