import SwiftUI

// Always on screen: what is open, and the walk through its risks.
struct HeaderBar: View {
    @ObservedObject var store: DocumentStore
    @ObservedObject var chat: ChatModel
    @Binding var showFiles: Bool

    private var title: String {
        store.document?.metaValue("title") ?? (store.filename.isEmpty ? "diffwc" : store.filename)
    }

    var body: some View {
        HStack(spacing: 12) {
            Button { showFiles.toggle() } label: { Image(systemName: "sidebar.left") }
                .help("Show or hide the file list")
            Text(title).font(.headline).lineLimit(1).truncationMode(.tail).help(title)
            Spacer()
            if store.document != nil { risks }
            if store.isDirty {
                Text("Edited").font(.caption).foregroundColor(.orange)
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

    @ViewBuilder private var risks: some View {
        let total = store.riskRows.count
        if total == 0 {
            Text("No risks marked").font(.callout).foregroundColor(.secondary)
        } else {
            HStack(spacing: 6) {
                Button { store.goToRisk(forward: false) } label: { Image(systemName: "chevron.up") }
                    .help("Previous risk (P)")
                Button { store.goToRisk(forward: true) } label: { Image(systemName: "chevron.down") }
                    .help("Next risk (N)")
                Text(store.riskPosition.map { "Risk \($0 + 1) of \(total)" } ?? "\(total) risk\(total == 1 ? "" : "s")")
                    .font(.callout.monospacedDigit())
                    .foregroundColor(Palette.tagColor("risk"))
            }
            .fixedSize()
        }
    }
}

struct DiskChangeBanner: View {
    @ObservedObject var store: DocumentStore

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
            Text("Another program changed this file. Your edits are kept here and are not saved yet.")
            Spacer()
            Button("Save As…") { store.saveAs() }
            Button("Discard My Edits and Reload") { store.reloadDiscardingEdits() }
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.orange.opacity(0.12))
    }
}

// The first thing in the scroll view: what the change is about.
struct OverviewView: View {
    let doc: Document
    @ObservedObject var store: DocumentStore

    private static let shownElsewhere: Set<String> = ["title", "summary"]

    private var tagCounts: [(tag: String, count: Int)] {
        var counts: [String: Int] = [:]
        for row in doc.rows { for c in row.comments { counts[c.tag, default: 0] += 1 } }
        // Risks first, then the most frequent.
        let tags = counts.keys.sorted { a, b in
            if (a == "risk") != (b == "risk") { return a == "risk" }
            if counts[a]! != counts[b]! { return counts[a]! > counts[b]! }
            return a < b
        }
        return tags.map { (tag: $0, count: counts[$0]!) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let summary = doc.metaValue("summary") {
                Text(summary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 820, alignment: .leading)
            }
            HStack(spacing: 14) {
                Text("\(store.files.count) file\(store.files.count == 1 ? "" : "s")")
                    .foregroundColor(.secondary)
                ForEach(tagCounts, id: \.tag) { item in
                    Text("\(item.count) \(item.tag)").foregroundColor(Palette.tagColor(item.tag))
                }
            }
            .font(.callout.weight(.medium))
            let details = doc.meta.filter { !Self.shownElsewhere.contains($0.key) }
            if !details.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(details.enumerated()), id: \.offset) { _, m in
                        Text("\(m.key): \(m.value)")
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .font(.caption)
                .foregroundColor(.secondary)
                .frame(maxWidth: 820, alignment: .leading)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct FileSidebar: View {
    @ObservedObject var store: DocumentStore

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 1) {
                ForEach(store.files) { file in
                    Button { store.jump(to: file.id, toTop: true) } label: { label(file) }
                        .buttonStyle(.plain)
                        .help(file.path)
                }
            }
            .padding(6)
        }
        .background(Color.secondary.opacity(0.05))
    }

    private func label(_ file: FileEntry) -> some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                Text(file.name).font(.callout).lineLimit(1).truncationMode(.middle)
                if !file.folder.isEmpty {
                    Text(file.folder)
                        .font(.caption2).foregroundColor(.secondary)
                        .lineLimit(1).truncationMode(.head)
                }
            }
            Spacer(minLength: 4)
            if file.risks > 0 {
                Text("\(file.risks)")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundColor(.white)
                    .padding(.horizontal, 6).padding(.vertical, 1)
                    .background(Capsule().fill(Palette.tagColor("risk")))
                    .accessibilityLabel("\(file.risks) risks")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 5)
            .fill(store.currentFile == file.id ? Color.accentColor.opacity(0.18) : Color.clear))
        .contentShape(Rectangle())
    }
}
