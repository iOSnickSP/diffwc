import SwiftUI
import AppKit

struct Selection: Equatable {
    let rowID: UUID
    let text: String
    let start: Int
    let end: Int
}

@MainActor
final class DocumentStore: ObservableObject {
    @Published var document: Document?
    @Published var filename: String = ""
    @Published var isDirty = false
    @Published private(set) var path: String?
    @Published var editingCommentID: UUID?
    @Published var activeSelection: Selection?

    private var lineIndex: [String: [Int: UUID]] = [:]
    private var globalLineIndex: [Int: UUID] = [:]

    func loadFromCommandLineOrPrompt() {
        let args = CommandLine.arguments.dropFirst()
        if let p = args.first(where: { FileManager.default.fileExists(atPath: $0) }) { load(path: p) }
    }

    func load(path: String) {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return }
        document = Parser.parse(text)
        filename = (path as NSString).lastPathComponent
        self.path = path
        isDirty = false
        editingCommentID = nil
        activeSelection = nil
        rebuildIndex()
    }

    func openPanel() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url { load(path: url.path) }
    }

    func save() {
        guard let doc = document, let path = path else { return }
        let text = Writer.serialize(doc)
        do {
            try text.write(toFile: path, atomically: true, encoding: .utf8)
            isDirty = false
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    private func rebuildIndex() {
        lineIndex = [:]; globalLineIndex = [:]
        guard let doc = document else { return }
        for row in doc.rows {
            guard let n = row.newLine else { continue }
            if let f = row.file { lineIndex[f, default: [:]][n] = row.id }
            if globalLineIndex[n] == nil { globalLineIndex[n] = row.id }
        }
    }

    func row(_ id: UUID) -> Row? { document?.rows.first(where: { $0.id == id }) }

    @discardableResult
    func addComment(toRow rowID: UUID, tag: String = "note", text: String = "") -> UUID? {
        guard var doc = document, let idx = doc.rows.firstIndex(where: { $0.id == rowID }) else { return nil }
        let c = Comment(tag: tag, text: text)
        doc.rows[idx].comments.append(c)
        document = doc; isDirty = true
        editingCommentID = c.id
        return c.id
    }

    func updateComment(rowID: UUID, commentID: UUID, tag: String, text: String) {
        guard var doc = document,
              let ri = doc.rows.firstIndex(where: { $0.id == rowID }),
              let ci = doc.rows[ri].comments.firstIndex(where: { $0.id == commentID }) else { return }
        doc.rows[ri].comments[ci].tag = tag
        doc.rows[ri].comments[ci].text = text
        document = doc; isDirty = true
    }

    func deleteComment(rowID: UUID, commentID: UUID) {
        guard var doc = document, let ri = doc.rows.firstIndex(where: { $0.id == rowID }) else { return }
        doc.rows[ri].comments.removeAll { $0.id == commentID }
        document = doc; isDirty = true
    }

    func setSelection(rowID: UUID, text: String, start: Int, end: Int) {
        activeSelection = Selection(rowID: rowID, text: text, start: start, end: end)
    }

    func clearSelection(forRow rowID: UUID) {
        if activeSelection?.rowID == rowID { activeSelection = nil }
    }

    func rowID(forLine n: Int, file: String?) -> UUID? {
        if let f = file {
            if let m = lineIndex[f], let id = m[n] { return id }
            for (k, m) in lineIndex where k.hasSuffix(f) || f.hasSuffix(k) {
                if let id = m[n] { return id }
            }
        }
        return globalLineIndex[n]
    }
}
