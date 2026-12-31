import SwiftUI

struct ChatMessage: Identifiable {
    enum Role { case user, assistant }
    let id = UUID()
    let role: Role
    let text: String
}

@MainActor
final class ChatModel: ObservableObject {
    @Published var messages: [ChatMessage] = []
    @Published var input = ""
    @Published var busy = false
    @Published var queued = 0
    @Published var threadId: String?
    @Published var open = false

    private var queue: [String] = []

    let store: DocumentStore
    init(store: DocumentStore) { self.store = store }

    // Called when another document opens: its chat starts from its own thread.
    func refreshThread() {
        messages = []
        queue = []
        queued = 0
        threadId = store.path.flatMap { Bridge.load(diffwcPath: $0) }
    }

    func askAbout(snippet: String, file: String?, line: Int?) {
        open = true
        let loc = line.map { "line \($0)" } ?? "this diff"
        input = "In \(file ?? "the diff") \(loc), about `\(snippet)`: "
    }

    // Enqueue a prompt. Input never blocks; prompts run one at a time in order
    // (a single Claude thread must be sequential), in the background.
    func send() {
        let prompt = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, store.path != nil else { return }
        messages.append(ChatMessage(role: .user, text: prompt))
        input = ""
        queue.append(prompt)
        queued = queue.count
        pump()
    }

    private func pump() {
        guard !busy, let path = store.path, !queue.isEmpty else { return }
        busy = true
        let prompt = queue.removeFirst()
        queued = queue.count
        let cwd = (path as NSString).deletingLastPathComponent
        let resume = threadId

        Task.detached {
            let res = ChatDriver.run(prompt: prompt, cwd: cwd, resume: resume)
            await MainActor.run { [weak self] in
                guard let self = self else { return }
                if let sid = res.sessionId { Bridge.save(threadId: sid, diffwcPath: path) }
                // The answer may arrive after the user has opened another file.
                if self.store.path == path {
                    self.messages.append(ChatMessage(role: .assistant, text: res.text))
                    if let sid = res.sessionId { self.threadId = sid }
                }
                self.busy = false
                self.pump()
            }
        }
    }
}
