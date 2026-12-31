import Foundation

enum Writer {
    static func serialize(_ doc: Document) -> String {
        var out: [String] = []
        out.append(doc.magic.isEmpty ? "#!diffwc v1" : doc.magic)
        for m in doc.meta {
            out.append("#% \(m.key): \(m.value)")
        }
        for row in doc.rows {
            for c in row.comments {
                let tagged = c.hasExplicitTag || c.tag != "note"
                let body = tagged ? "[\(c.tag)] \(c.text)" : c.text
                for line in body.components(separatedBy: "\n") {
                    out.append(line.isEmpty ? "#%" : "#% \(line)")
                }
            }
            out.append(row.hasCR ? row.text + "\r" : row.text)
        }
        // A trailing newline in the source is already an empty last row.
        return out.joined(separator: "\n")
    }
}
