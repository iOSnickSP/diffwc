import SwiftUI
import AppKit
import Combine

@main
struct DiffwcViewerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings { EmptyView() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    let store = DocumentStore()
    lazy var chat = ChatModel(store: store)
    private var window: NSWindow?
    private var subscriptions: Set<AnyCancellable> = []
    private var diskTimer: Timer?
    private var eventMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        store.loadFromCommandLine()

        let hosting = NSHostingController(rootView: ContentView(store: store, chat: chat))
        let w = NSWindow(contentViewController: hosting)
        w.title = "diffwc"
        w.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        w.setContentSize(NSSize(width: 1300, height: 850))
        w.contentMinSize = NSSize(width: 900, height: 600)
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.center()
        w.makeKeyAndOrderFront(nil)
        self.window = w

        store.$path.sink { [weak w] path in
            w?.title = path.map { ($0 as NSString).lastPathComponent } ?? "diffwc"
            w?.representedURL = path.map { URL(fileURLWithPath: $0) }
        }.store(in: &subscriptions)
        store.$isDirty.sink { [weak w] in w?.isDocumentEdited = $0 }.store(in: &subscriptions)

        diskTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.store.checkDisk() }
        }
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) ?? false } ? nil : event
        }

        buildMenu()
        NSApp.activate(ignoringOtherApps: true)
    }

    // Finder, the Dock and `open` deliver files here.
    func application(_ application: NSApplication, open urls: [URL]) {
        if let url = urls.first(where: \.isFileURL) { store.open(path: url.path) }
        window?.makeKeyAndOrderFront(nil)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        store.confirmLosingEdits() ? .terminateNow : .terminateCancel
    }

    // Closing the only window quits, and quitting asks about unsaved edits.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        NSApp.terminate(nil)
        return false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { window?.makeKeyAndOrderFront(nil) }
        return true
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard event.window === window else { return false }
        if event.type == .keyDown { return handleKey(event) }
        guard event.clickCount == 2, let content = window?.contentView,
              let hit = CommentMarker.find(at: event.locationInWindow, in: content) else { return false }
        store.beginEditing(rowID: hit.rowID, commentID: hit.commentID)
        return true
    }

    // N and P walk the risks unless the user is typing. Key codes, not
    // characters, so they work in any keyboard layout.
    private func handleKey(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        guard modifiers.isEmpty else { return false }
        if let text = window?.firstResponder as? NSTextView, text.isEditable { return false }
        switch event.keyCode {
        case 45: store.goToRisk(forward: true)
        case 35: store.goToRisk(forward: false)
        default: return false
        }
        return true
    }

    @objc private func openDoc() { store.openPanel() }
    @objc private func saveDoc() { store.save() }
    @objc private func saveDocAs() { store.saveAs() }
    @objc private func nextRisk() { store.goToRisk(forward: true) }
    @objc private func previousRisk() { store.goToRisk(forward: false) }
    @objc private func openRecent(_ item: NSMenuItem) {
        if let url = item.representedObject as? URL { store.open(path: url.path) }
    }

    // Fills "Open Recent" each time it is shown.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let urls = NSDocumentController.shared.recentDocumentURLs
        for url in urls {
            let item = NSMenuItem(title: url.lastPathComponent, action: #selector(openRecent), keyEquivalent: "")
            item.target = self
            item.representedObject = url
            item.toolTip = url.path
            menu.addItem(item)
        }
        if !urls.isEmpty { menu.addItem(.separator()) }
        let clear = NSMenuItem(title: "Clear Menu", action: #selector(NSDocumentController.clearRecentDocuments(_:)), keyEquivalent: "")
        clear.target = NSDocumentController.shared
        menu.addItem(clear)
    }

    private func buildMenu() {
        let main = NSMenu()

        func submenu(_ title: String) -> NSMenu {
            let item = NSMenuItem()
            main.addItem(item)
            let menu = NSMenu(title: title)
            item.submenu = menu
            return menu
        }
        func add(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = self
            menu.addItem(item)
        }

        let appMenu = submenu("")
        appMenu.addItem(withTitle: "Quit diffwc", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let fileMenu = submenu("File")
        add(fileMenu, "Open…", #selector(openDoc), "o")
        let recent = NSMenuItem(title: "Open Recent", action: nil, keyEquivalent: "")
        let recentMenu = NSMenu(title: "Open Recent")
        recentMenu.delegate = self
        recent.submenu = recentMenu
        fileMenu.addItem(recent)
        fileMenu.addItem(.separator())
        add(fileMenu, "Save", #selector(saveDoc), "s")
        add(fileMenu, "Save As…", #selector(saveDocAs), "S")

        let editMenu = submenu("Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "Cut", action: Selector(("cut:")), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: Selector(("copy:")), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: Selector(("paste:")), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: Selector(("selectAll:")), keyEquivalent: "a")

        let goMenu = submenu("Go")
        add(goMenu, "Next Risk", #selector(nextRisk), "]")
        add(goMenu, "Previous Risk", #selector(previousRisk), "[")

        NSApp.mainMenu = main
    }
}
