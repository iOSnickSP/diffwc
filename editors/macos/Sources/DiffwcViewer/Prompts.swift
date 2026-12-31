import AppKit

enum UnsavedChoice { case save, discard, cancel }
enum ConflictChoice { case overwrite, saveAs, cancel }

// The questions the store asks the user. Tests replace the closures.
@MainActor
struct Prompts {
    var unsaved: (_ filename: String) -> UnsavedChoice = { name in
        let a = NSAlert()
        a.messageText = "Save the changes to \(name)?"
        a.informativeText = "Your comments will be lost if you don't save them."
        a.addButton(withTitle: "Save")
        a.addButton(withTitle: "Cancel")
        a.addButton(withTitle: "Don't Save")
        switch a.runModal() {
        case .alertFirstButtonReturn: return .save
        case .alertThirdButtonReturn: return .discard
        default: return .cancel
        }
    }

    var conflict: (_ filename: String) -> ConflictChoice = { name in
        let a = NSAlert()
        a.alertStyle = .warning
        a.messageText = "\(name) was changed by another program."
        a.informativeText = "Overwriting it will lose those changes. Save As keeps both versions."
        a.addButton(withTitle: "Save As…")
        a.addButton(withTitle: "Cancel")
        a.addButton(withTitle: "Overwrite")
        switch a.runModal() {
        case .alertFirstButtonReturn: return .saveAs
        case .alertThirdButtonReturn: return .overwrite
        default: return .cancel
        }
    }

    var saveURL: (_ suggestedPath: String) -> URL? = { path in
        let panel = NSSavePanel()
        let url = URL(fileURLWithPath: path)
        panel.directoryURL = url.deletingLastPathComponent()
        panel.nameFieldStringValue = url.deletingPathExtension().lastPathComponent + "-2." + url.pathExtension
        return panel.runModal() == .OK ? panel.url : nil
    }

    var error: (_ message: String) -> Void = { message in
        let a = NSAlert()
        a.alertStyle = .warning
        a.messageText = message
        a.runModal()
    }
}
