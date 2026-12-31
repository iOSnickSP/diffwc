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

    // The reserved tags of SPEC.md. Anything else reads back as "note".
    static let allTags = ["note", "doc", "inline", "move", "merge", "ws", "lint", "risk", "suggest"]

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
        default:         return Color(red: 0.45, green: 0.62, blue: 0.70)
        }
    }
}
