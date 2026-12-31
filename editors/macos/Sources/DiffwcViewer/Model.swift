import Foundation

enum RowKind {
    case fileHeader, meta, hunk, add, del, context, blank
}

struct Comment: Identifiable, Equatable {
    var id = UUID()
    var tag: String
    var text: String
    // False for a comment written without a tag; "note" is then only implied.
    var hasExplicitTag = true

    var isRisk: Bool { tag.lowercased() == "risk" }
}

struct Row: Identifiable {
    // Position in the diff without its comments. It survives a reload that only
    // changes comments, so the scroll position does too.
    let id: Int
    let kind: RowKind
    let text: String
    var comments: [Comment]
    var oldLine: Int?
    var newLine: Int?
    var file: String?
    // CR is kept apart from the text: hidden on screen, restored on save.
    var hasCR = false
}

struct Document {
    var magic: String
    var meta: [(key: String, value: String)]
    var rows: [Row]

    func metaValue(_ key: String) -> String? {
        meta.first(where: { $0.key == key })?.value
    }
}

// One changed file, as listed in the sidebar.
struct FileEntry: Identifiable, Equatable {
    let id: Int  // the row that opens the file
    let path: String
    var risks = 0
    var comments = 0

    var name: String { (path as NSString).lastPathComponent }
    var folder: String { (path as NSString).deletingLastPathComponent }
}

extension Document {
    // A file opens with "diff --git", or with "--- " in a diff that has no such line.
    var files: [FileEntry] {
        var out: [FileEntry] = []
        var headerOpen = false
        for (i, row) in rows.enumerated() {
            switch row.kind {
            case .fileHeader:
                out.append(FileEntry(id: row.id, path: Document.path(fromHeader: row)))
                headerOpen = true
            case .meta where row.text.hasPrefix("--- "):
                if !headerOpen {
                    let next = i + 1 < rows.count ? rows[i + 1].text : ""
                    out.append(FileEntry(id: row.id, path: Document.path(old: row.text, new: next)))
                    headerOpen = true
                }
            case .hunk:
                headerOpen = false
            default:
                break
            }
            guard !out.isEmpty else { continue }
            out[out.count - 1].comments += row.comments.count
            out[out.count - 1].risks += row.comments.filter(\.isRisk).count
        }
        return out
    }

    static func path(fromHeader row: Row) -> String {
        if let r = row.text.range(of: " b/", options: .backwards) { return String(row.text[r.upperBound...]) }
        return row.file ?? row.text
    }

    private static func path(old: String, new: String) -> String {
        func clean(_ s: String) -> String {
            var p = String(s.dropFirst(4))
            if let tab = p.firstIndex(of: "\t") { p = String(p[..<tab]) }
            return p.hasPrefix("a/") || p.hasPrefix("b/") ? String(p.dropFirst(2)) : p
        }
        let n = new.hasPrefix("+++ ") ? clean(new) : ""
        return n.isEmpty || n == "/dev/null" ? clean(old) : n
    }
}
