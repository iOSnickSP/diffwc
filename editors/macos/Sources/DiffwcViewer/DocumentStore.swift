import SwiftUI
import AppKit

struct Selection: Equatable {
    let rowID: Int
    let text: String
    let start: Int
    let end: Int
}

// The comment being edited. It is separate from the document so that typing
// redraws only the editor, and it lives in the store so that saving, quitting
// and scrolling away do not lose it.
@MainActor
final class Draft: ObservableObject {
    let rowID: Int
    let commentID: UUID
    let original: String
    @Published var text: String

    init(rowID: Int, commentID: UUID, text: String) {
        self.rowID = rowID
        self.commentID = commentID
        self.original = text
        self.text = text
    }
}

struct ScrollRequest: Equatable {
    let id = UUID()
    let rowID: Int
    let toTop: Bool
}

@MainActor
final class DocumentStore: ObservableObject {
    @Published private(set) var document: Document?
    @Published private(set) var filename: String = ""
    @Published private(set) var isDirty = false
    @Published private(set) var path: String?
    @Published private(set) var draft: Draft?
    @Published var activeSelection: Selection?
    @Published private(set) var changedOnDisk = false

    // Derived from the document; refreshed whenever it changes.
    @Published private(set) var files: [FileEntry] = []
    @Published private(set) var visibleRows: [Row] = []
    @Published private(set) var riskRows: [Int] = []

    @Published var expandedComments: Set<UUID> = []
    @Published private(set) var cursor: Int?
    @Published private(set) var scrollRequest: ScrollRequest?

    var prompts = Prompts()

    private var lineIndex: [String: [Int: Int]] = [:]
    private var globalLineIndex: [Int: Int] = [:]

    private struct Stamp: Equatable { let modified: Date?; let size: Int?; let inode: Int? }
    private var diskData: Data?
    private var diskStamp: Stamp?
    private var savedText = ""

    // MARK: Opening

    func loadFromCommandLine() {
        guard path == nil else { return }
        let args = CommandLine.arguments.dropFirst()
        if let p = args.first(where: { FileManager.default.fileExists(atPath: $0) }) { open(path: p) }
    }

    func openPanel() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url { open(path: url.path) }
    }

    // Opens a file on the user's behalf: asks about unsaved edits first.
    @discardableResult
    func open(path newPath: String) -> Bool {
        let full = URL(fileURLWithPath: newPath).standardizedFileURL.path
        if full == path {
            checkDisk()
            return true
        }
        guard confirmLosingEdits() else { return false }
        guard load(path: full) else {
            prompts.error("Can't open \((full as NSString).lastPathComponent): it is missing, unreadable, or not UTF-8 text.")
            return false
        }
        NSDocumentController.shared.noteNewRecentDocumentURL(URL(fileURLWithPath: full))
        return true
    }

    @discardableResult
    func load(path newPath: String) -> Bool {
        let stamp = Self.stamp(newPath)
        guard let data = FileManager.default.contents(atPath: newPath),
              let text = String(data: data, encoding: .utf8) else { return false }

        var doc = Parser.parse(text)
        let sameFile = newPath == path
        if sameFile, let old = document {
            keepCommentIDs(from: old, in: &doc)
        } else {
            expandedComments = []
            cursor = nil
        }
        path = newPath
        filename = (newPath as NSString).lastPathComponent
        diskData = data
        diskStamp = stamp
        savedText = Writer.serialize(doc)
        draft = nil
        activeSelection = nil
        changedOnDisk = false
        setDocument(doc)
        rebuildIndex()
        if let c = cursor, c >= doc.rows.count { cursor = nil }
        return true
    }

    private func keepCommentIDs(from old: Document, in new: inout Document) {
        for i in new.rows.indices where i < old.rows.count {
            let before = old.rows[i].comments
            for j in new.rows[i].comments.indices where j < before.count {
                if before[j].text == new.rows[i].comments[j].text { new.rows[i].comments[j].id = before[j].id }
            }
        }
    }

    // MARK: Saving

    var hasUnsavedEdits: Bool {
        isDirty || (draft.map { $0.text != $0.original } ?? false)
    }

    @discardableResult
    func save() -> Bool {
        finishEditing()
        guard document != nil, let path = path else { return false }
        if let current = FileManager.default.contents(atPath: path), current != diskData {
            switch prompts.conflict(filename) {
            case .overwrite: break
            case .saveAs: return saveAs()
            case .cancel: return false
            }
        }
        return write(to: path)
    }

    @discardableResult
    func saveAs() -> Bool {
        finishEditing()
        guard document != nil, let path = path, let url = prompts.saveURL(path) else { return false }
        return write(to: url.standardizedFileURL.path)
    }

    private func write(to target: String) -> Bool {
        guard let doc = document else { return false }
        let text = Writer.serialize(doc)
        let data = Data(text.utf8)
        do {
            // An atomic write would replace a symlink instead of its target.
            try data.write(to: URL(fileURLWithPath: target).resolvingSymlinksInPath(), options: .atomic)
        } catch {
            prompts.error("Can't save \((target as NSString).lastPathComponent): \(error.localizedDescription)")
            return false
        }
        path = target
        filename = (target as NSString).lastPathComponent
        diskData = data
        diskStamp = Self.stamp(target)
        savedText = text
        isDirty = false
        changedOnDisk = false
        return true
    }

    // True when the caller may replace or close the document: there is nothing to
    // lose, the edits are saved, or the user gave them up.
    func confirmLosingEdits() -> Bool {
        guard hasUnsavedEdits else { return true }
        switch prompts.unsaved(filename) {
        case .save: return save()
        case .discard: return true
        case .cancel: return false
        }
    }

    // MARK: Changes made by other programs

    // Called every second. A clean document follows the file; one with edits
    // stays as it is and only reports that the file has moved on.
    func checkDisk() {
        guard let path = path else { return }
        let now = Self.stamp(path)
        guard now != diskStamp, let data = FileManager.default.contents(atPath: path) else { return }
        if data == diskData {
            diskStamp = now
            changedOnDisk = false
        } else if hasUnsavedEdits {
            changedOnDisk = true
        } else {
            load(path: path)
        }
    }

    func reloadDiscardingEdits() {
        guard let path = path else { return }
        if !load(path: path) { prompts.error("Can't read \(filename).") }
    }

    private static func stamp(_ path: String) -> Stamp? {
        let real = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
        guard let a = try? FileManager.default.attributesOfItem(atPath: real) else { return nil }
        return Stamp(modified: a[.modificationDate] as? Date, size: a[.size] as? Int, inode: a[.systemFileNumber] as? Int)
    }

    // MARK: Editing

    func row(_ id: Int) -> Row? {
        guard let rows = document?.rows, rows.indices.contains(id) else { return nil }
        return rows[id]
    }

    func addComment(toRow rowID: Int, tag: String = "note", text: String = "") {
        finishEditing()
        let c = Comment(tag: tag, text: text)
        change(rowID) { $0.append(c) }
        beginEditing(rowID: rowID, commentID: c.id)
    }

    func beginEditing(rowID: Int, commentID: UUID) {
        guard draft?.commentID != commentID else { return }
        finishEditing()
        guard let c = row(rowID)?.comments.first(where: { $0.id == commentID }) else { return }
        draft = Draft(rowID: rowID, commentID: commentID, text: c.text)
    }

    // Keeps the edited text. An empty comment says nothing, so it is removed.
    func finishEditing() {
        guard let d = draft else { return }
        draft = nil
        let text = d.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            deleteComment(rowID: d.rowID, commentID: d.commentID)
        } else if d.text != d.original {
            changeComment(d.rowID, d.commentID) { c in
                c.text = Parser.protectContinuations(text)
                let first = c.text.components(separatedBy: "\n")[0]
                if !c.hasExplicitTag && Parser.standsAlone(first) { c.hasExplicitTag = true }
            }
        }
    }

    func cancelEditing() {
        guard let d = draft else { return }
        draft = nil
        if d.original.isEmpty { deleteComment(rowID: d.rowID, commentID: d.commentID) }
    }

    func setTag(_ tag: String, rowID: Int, commentID: UUID) {
        changeComment(rowID, commentID) { $0.tag = tag }
    }

    func deleteComment(rowID: Int, commentID: UUID) {
        if draft?.commentID == commentID { draft = nil }
        change(rowID) { $0.removeAll { $0.id == commentID } }
    }

    private func changeComment(_ rowID: Int, _ commentID: UUID, _ body: (inout Comment) -> Void) {
        change(rowID) { comments in
            if let i = comments.firstIndex(where: { $0.id == commentID }) { body(&comments[i]) }
        }
    }

    private func change(_ rowID: Int, _ body: (inout [Comment]) -> Void) {
        guard var doc = document, doc.rows.indices.contains(rowID) else { return }
        body(&doc.rows[rowID].comments)
        setDocument(doc)
        isDirty = Writer.serialize(doc) != savedText
    }

    private func setDocument(_ doc: Document) {
        document = doc
        let f = doc.files
        let openers = Set(f.map(\.id))
        files = f
        visibleRows = doc.rows.filter { $0.kind != .meta || !$0.comments.isEmpty || openers.contains($0.id) }
        riskRows = doc.rows.filter { $0.comments.contains(where: \.isRisk) }.map(\.id)
        isDirty = isDirty && path != nil && Writer.serialize(doc) != savedText
    }

    // MARK: Navigation

    var riskPosition: Int? { cursor.flatMap { riskRows.firstIndex(of: $0) } }

    var currentFile: Int? {
        guard let c = cursor else { return nil }
        return files.last(where: { $0.id <= c })?.id
    }

    // Moves to the nearest risk after or before the cursor, wrapping at the ends.
    func goToRisk(forward: Bool) {
        guard let first = riskRows.first, let last = riskRows.last else { return }
        let at = cursor ?? (forward ? -1 : Int.max)
        let next = forward ? riskRows.first { $0 > at } ?? first : riskRows.last { $0 < at } ?? last
        jump(to: next)
    }

    func jump(to rowID: Int, toTop: Bool = false) {
        cursor = rowID
        scrollRequest = ScrollRequest(rowID: rowID, toTop: toTop)
    }

    func setSelection(rowID: Int, text: String, start: Int, end: Int) {
        activeSelection = Selection(rowID: rowID, text: text, start: start, end: end)
    }

    func clearSelection(forRow rowID: Int) {
        if activeSelection?.rowID == rowID { activeSelection = nil }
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

    func rowID(forLine n: Int, file: String?) -> Int? {
        if let f = file {
            if let m = lineIndex[f], let id = m[n] { return id }
            for (k, m) in lineIndex where k.hasSuffix(f) || f.hasSuffix(k) {
                if let id = m[n] { return id }
            }
        }
        return globalLineIndex[n]
    }
}
