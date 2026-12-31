import SwiftUI
import AppKit

enum Palette {
    static func diffColor(_ kind: RowKind) -> Color {
        switch kind {
        case .add:        return Color(red: 0.30, green: 0.69, blue: 0.31)
        case .del:        return Color(red: 0.90, green: 0.30, blue: 0.24)
        case .hunk:       return Color(red: 0.26, green: 0.65, blue: 0.96)
        case .fileHeader: return Color(red: 0.61, green: 0.49, blue: 0.99)
        case .meta:       return .secondary
        case .context:    return .primary
        case .blank:      return .primary
        }
    }

    static func nsDiffColor(_ kind: RowKind) -> NSColor {
        switch kind {
        case .add:        return NSColor(calibratedRed: 0.30, green: 0.69, blue: 0.31, alpha: 1)
        case .del:        return NSColor(calibratedRed: 0.90, green: 0.30, blue: 0.24, alpha: 1)
        case .hunk:       return NSColor(calibratedRed: 0.26, green: 0.65, blue: 0.96, alpha: 1)
        case .fileHeader: return NSColor(calibratedRed: 0.61, green: 0.49, blue: 0.99, alpha: 1)
        case .meta:       return NSColor.secondaryLabelColor
        case .context, .blank: return NSColor.labelColor
        }
    }

    static func diffBackground(_ kind: RowKind) -> Color {
        switch kind {
        case .add:        return Color.green.opacity(0.10)
        case .del:        return Color.red.opacity(0.10)
        case .hunk:       return Color.blue.opacity(0.08)
        case .fileHeader: return Color.purple.opacity(0.06)
        default:          return Color.clear
        }
    }

    // Tags carry two axes: change-type (merge/move/...) and code-domain
    // (ui/net/data/...). The in-app AI can color a comment by meaning via a
    // domain tag — ui = turquoise, etc.
    static let changeTags = ["note", "doc", "inline", "move", "merge", "ws", "lint", "risk", "suggest"]
    static let domainTags = ["ui", "net", "data", "logic", "perf", "security", "test"]
    static var allTags: [String] { changeTags + domainTags }

    static func tagColor(_ tag: String) -> Color {
        switch tag.lowercased() {
        case "merge":    return Color(red: 0.61, green: 0.49, blue: 0.99)
        case "move":     return Color(red: 0.26, green: 0.65, blue: 0.96)
        case "inline":   return Color(red: 0.30, green: 0.69, blue: 0.31)
        case "doc":      return Color(red: 0.85, green: 0.43, blue: 0.84)
        case "ws":       return Color(red: 0.55, green: 0.55, blue: 0.58)
        case "lint":     return Color(red: 0.95, green: 0.61, blue: 0.07)
        case "risk":     return Color(red: 0.90, green: 0.30, blue: 0.24)
        case "suggest":  return Color(red: 0.40, green: 0.80, blue: 0.55)
        case "ui":       return Color(red: 0.00, green: 0.74, blue: 0.74)
        case "net":      return Color(red: 0.20, green: 0.55, blue: 0.95)
        case "data":     return Color(red: 0.78, green: 0.56, blue: 0.20)
        case "logic":    return Color(red: 0.60, green: 0.45, blue: 0.90)
        case "perf":     return Color(red: 0.95, green: 0.45, blue: 0.20)
        case "security": return Color(red: 0.90, green: 0.25, blue: 0.35)
        case "test":     return Color(red: 0.45, green: 0.70, blue: 0.45)
        default:         return Color(red: 0.45, green: 0.62, blue: 0.70)
        }
    }
}
