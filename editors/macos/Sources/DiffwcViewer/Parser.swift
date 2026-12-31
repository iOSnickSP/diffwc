import Foundation

enum Parser {
    static func parse(_ input: String) -> Document {
        var magic = ""
        var meta: [(key: String, value: String)] = []
        var rows: [Row] = []
        var pending: [Comment] = []

        var curFile: String? = nil
        var oldCounter: Int? = nil
        var newCounter: Int? = nil
        var seenDiff = false
        var prevIsOldHeader = false

        let lines = input.components(separatedBy: "\n")
        for (i, raw) in lines.enumerated() {
            let hasCR = raw.hasSuffix("\r")
            let line = hasCR ? String(raw.dropLast()) : raw

            if i == 0 && line.hasPrefix("#!diffwc") { magic = line; continue }

            if line.hasPrefix("#%") {
                var body = String(line.dropFirst(2))
                if body.hasPrefix(" ") { body.removeFirst() }
                if let c = parseComment(body) {
                    pending.append(c)
                } else if !seenDiff, let m = parseMeta(body) {
                    meta.append(m)
                } else if !pending.isEmpty {
                    pending[pending.count - 1].text += "\n" + body
                } else {
                    pending.append(Comment(tag: "note", text: body, hasExplicitTag: false))
                }
                continue
            }

            // Inside a hunk, "--- x" is a deleted "-- x" line unless "+++ " follows.
            let inHunk = oldCounter != nil
            let nextIsNewHeader = i + 1 < lines.count && lines[i + 1].hasPrefix("+++ ")
            let isOldHeader = line.hasPrefix("--- ") && (!inHunk || nextIsNewHeader)
            let isNewHeader = line.hasPrefix("+++ ") && (!inHunk || prevIsOldHeader)
            prevIsOldHeader = isOldHeader

            let kind = classify(line, isPathHeader: isOldHeader || isNewHeader)
            if kind != .blank { seenDiff = true }

            switch kind {
            case .fileHeader:
                curFile = pathFromDiffGit(line) ?? curFile
                oldCounter = nil; newCounter = nil
            case .meta:
                if isOldHeader { oldCounter = nil; newCounter = nil }
                if isNewHeader { curFile = stripPrefix(line, "+++ ") ?? curFile }
            case .hunk:
                let (o, n) = hunkStarts(line); oldCounter = o; newCounter = n
            default:
                break
            }

            var oldLine: Int? = nil
            var newLine: Int? = nil
            switch kind {
            case .context, .blank:
                if let o = oldCounter { oldLine = o; oldCounter = o + 1 }
                if let n = newCounter { newLine = n; newCounter = n + 1 }
            case .add:
                if let n = newCounter { newLine = n; newCounter = n + 1 }
            case .del:
                if let o = oldCounter { oldLine = o; oldCounter = o + 1 }
            default:
                break
            }

            rows.append(Row(id: rows.count, kind: kind, text: line, comments: pending, oldLine: oldLine, newLine: newLine, file: curFile, hasCR: hasCR))
            pending.removeAll()
        }

        if !pending.isEmpty {
            rows.append(Row(id: rows.count, kind: .blank, text: "", comments: pending, oldLine: nil, newLine: nil, file: curFile))
        }
        return Document(magic: magic, meta: meta, rows: rows)
    }

    // Comment text can hold any line, but a continuation line that looks like
    // "[tag] x" or "key: value" would read back as a comment or metadata of its
    // own. One extra space keeps it a continuation.
    static func protectContinuations(_ text: String) -> String {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        return lines.enumerated().map { i, line in
            i > 0 && standsAlone(line) ? " " + line : line
        }.joined(separator: "\n")
    }

    static func standsAlone(_ line: String) -> Bool {
        parseComment(line) != nil || parseMeta(line) != nil
    }

    private static func isNameChar(_ c: Character) -> Bool {
        c.isLetter || c.isNumber || c == "-" || c == "_"
    }

    private static func parseComment(_ s: String) -> Comment? {
        guard s.hasPrefix("[") else { return nil }
        guard let close = s.firstIndex(of: "]") else { return nil }
        let tag = String(s[s.index(after: s.startIndex)..<close])
        guard !tag.isEmpty, tag.allSatisfy(isNameChar) else { return nil }
        var rest = String(s[s.index(after: close)...])
        if rest.hasPrefix(" ") { rest.removeFirst() }
        return Comment(tag: tag, text: rest)
    }

    private static func parseMeta(_ s: String) -> (key: String, value: String)? {
        guard let colon = s.firstIndex(of: ":") else { return nil }
        let key = String(s[..<colon])
        guard !key.isEmpty, key.allSatisfy(isNameChar) else { return nil }
        var val = String(s[s.index(after: colon)...])
        guard val.hasPrefix(" ") else { return nil }
        val.removeFirst()
        return (key, val)
    }

    private static func classify(_ line: String, isPathHeader: Bool) -> RowKind {
        if line.hasPrefix("diff --git") { return .fileHeader }
        if line.hasPrefix("@@") { return .hunk }
        if isPathHeader || line.hasPrefix("index ") { return .meta }
        if line.hasPrefix("+") { return .add }
        if line.hasPrefix("-") { return .del }
        if line.isEmpty { return .blank }
        return .context
    }

    private static func hunkStarts(_ line: String) -> (Int?, Int?) {
        var old: Int? = nil
        var new: Int? = nil
        if let r = line.range(of: "-") {
            var s = ""
            for ch in line[r.upperBound...] { if ch.isNumber { s.append(ch) } else { break } }
            old = Int(s)
        }
        if let r = line.range(of: "+") {
            var s = ""
            for ch in line[r.upperBound...] { if ch.isNumber { s.append(ch) } else { break } }
            new = Int(s)
        }
        return (old, new)
    }

    private static func pathFromDiffGit(_ line: String) -> String? {
        let parts = line.split(separator: " ")
        guard let last = parts.last else { return nil }
        return stripAB(String(last))
    }

    private static func stripPrefix(_ s: String, _ p: String) -> String? {
        guard s.hasPrefix(p) else { return nil }
        return stripAB(String(s.dropFirst(p.count)))
    }

    private static func stripAB(_ s: String) -> String {
        if s.hasPrefix("a/") || s.hasPrefix("b/") { return String(s.dropFirst(2)) }
        return s
    }
}
