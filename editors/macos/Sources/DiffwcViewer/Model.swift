import Foundation

enum RowKind {
    case fileHeader, meta, hunk, add, del, context, blank
}

struct Comment: Identifiable, Equatable {
    let id = UUID()
    var tag: String
    var text: String
    // False for a comment written without a tag; "note" is then only implied.
    var hasExplicitTag = true
}

struct Row: Identifiable {
    let id = UUID()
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
