import AppKit

enum Highlighter {
    static let base = NSColor.labelColor
    static let keyword = NSColor(calibratedRed: 0.80, green: 0.30, blue: 0.55, alpha: 1)
    static let string = NSColor(calibratedRed: 0.92, green: 0.46, blue: 0.42, alpha: 1)
    static let comment = NSColor(calibratedRed: 0.50, green: 0.55, blue: 0.48, alpha: 1)
    static let number = NSColor(calibratedRed: 0.70, green: 0.58, blue: 0.28, alpha: 1)
    static let symbol = NSColor(calibratedRed: 0.55, green: 0.45, blue: 0.85, alpha: 1)
    static let constant = NSColor(calibratedRed: 0.25, green: 0.58, blue: 0.68, alpha: 1)

    static let rubyKeywords: Set<String> = [
        "BEGIN", "END", "alias", "and", "begin", "break", "case", "class", "def",
        "defined?", "do", "else", "elsif", "end", "ensure", "false", "for", "if",
        "in", "module", "next", "nil", "not", "or", "redo", "rescue", "retry",
        "return", "self", "super", "then", "true", "undef", "unless", "until",
        "when", "while", "yield", "require", "require_relative", "include", "extend",
        "attr_reader", "attr_accessor", "attr_writer", "private", "protected",
        "public", "raise", "lambda", "proc", "loop",
    ]

    static func attributed(_ line: String, kind: RowKind, file: String?, font: NSFont) -> NSAttributedString {
        let out = NSMutableAttributedString(string: line)
        let whole = NSRange(location: 0, length: (line as NSString).length)
        out.addAttribute(.font, value: font, range: whole)

        switch kind {
        case .add, .del, .context, .blank:
            out.addAttribute(.foregroundColor, value: base, range: whole)
            if isRuby(file) {
                for tok in rubyTokens(line) {
                    out.addAttribute(.foregroundColor, value: tok.color, range: NSRange(tok.range, in: line))
                }
            }
            if let f = line.first, f == "+" || f == "-" {
                out.addAttribute(.foregroundColor, value: Palette.nsDiffColor(kind), range: NSRange(location: 0, length: 1))
            }
        case .hunk, .meta, .fileHeader:
            out.addAttribute(.foregroundColor, value: Palette.nsDiffColor(kind), range: whole)
        }
        return out
    }

    static func isRuby(_ file: String?) -> Bool {
        guard let f = file?.lowercased() else { return false }
        return f.hasSuffix(".rb") || f.hasSuffix(".rbi") || f.hasSuffix(".rake")
            || f.hasSuffix(".gemspec") || f.hasSuffix("rakefile") || f.hasSuffix("gemfile")
    }

    private struct Tok { let range: Range<String.Index>; let color: NSColor }

    private static func rubyTokens(_ s: String) -> [Tok] {
        var toks: [Tok] = []
        func isIdentStart(_ c: Character) -> Bool { c == "_" || c.isLetter }
        func isIdent(_ c: Character) -> Bool { c == "_" || c.isLetter || c.isNumber }

        var i = s.startIndex
        while i < s.endIndex {
            let c = s[i]
            if c == "#" {
                toks.append(Tok(range: i..<s.endIndex, color: comment))
                break
            }
            if c == "\"" || c == "'" {
                let q = c
                var j = s.index(after: i)
                while j < s.endIndex {
                    if s[j] == "\\" {
                        j = s.index(after: j)
                        if j < s.endIndex { j = s.index(after: j) }
                        continue
                    }
                    if s[j] == q { j = s.index(after: j); break }
                    j = s.index(after: j)
                }
                toks.append(Tok(range: i..<j, color: string))
                i = j
                continue
            }
            if c == ":" {
                let n = s.index(after: i)
                if n < s.endIndex, isIdentStart(s[n]) {
                    var j = n
                    while j < s.endIndex, isIdent(s[j]) { j = s.index(after: j) }
                    toks.append(Tok(range: i..<j, color: symbol))
                    i = j
                    continue
                }
            }
            if c.isNumber {
                var j = i
                while j < s.endIndex, s[j].isNumber || s[j] == "." || s[j] == "_" || s[j] == "x" || s[j] == "e" {
                    j = s.index(after: j)
                }
                toks.append(Tok(range: i..<j, color: number))
                i = j
                continue
            }
            if isIdentStart(c) {
                var j = i
                while j < s.endIndex, isIdent(s[j]) { j = s.index(after: j) }
                if j < s.endIndex, s[j] == "?" || s[j] == "!" { j = s.index(after: j) }
                let word = String(s[i..<j])
                if rubyKeywords.contains(word) {
                    toks.append(Tok(range: i..<j, color: keyword))
                } else if let first = word.first, first.isUppercase {
                    toks.append(Tok(range: i..<j, color: constant))
                }
                i = j
                continue
            }
            i = s.index(after: i)
        }
        return toks
    }
}
