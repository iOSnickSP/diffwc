import Foundation

struct ChatTurnResult {
    let text: String
    let sessionId: String?
    let isError: Bool
}

// Drives the Claude Code CLI headless. MVP: read-only (--allowedTools Read),
// single JSON turn. The AI answers in chat; it does not write files yet.
enum ChatDriver {
    static func claudePath() -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = ["-lc", "command -v claude"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        try? p.run()
        p.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let s = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (s?.isEmpty ?? true) ? nil : s
    }

    static func run(prompt: String, cwd: String, resume: String?) -> ChatTurnResult {
        guard let claude = claudePath() else {
            return ChatTurnResult(text: "claude CLI not found on PATH. Install Claude Code.", sessionId: nil, isError: true)
        }
        var args = ["-p", prompt, "--output-format", "json", "--allowedTools", "Read"]
        if let r = resume { args += ["--resume", r] }

        let p = Process()
        p.executableURL = URL(fileURLWithPath: claude)
        p.arguments = args
        p.currentDirectoryURL = URL(fileURLWithPath: cwd)

        var env = ProcessInfo.processInfo.environment
        let extra = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        env["PATH"] = (env["PATH"].map { $0 + ":" } ?? "") + extra
        p.environment = env

        let out = Pipe()
        let err = Pipe()
        p.standardOutput = out
        p.standardError = err
        do { try p.run() } catch {
            return ChatTurnResult(text: "launch failed: \(error.localizedDescription)", sessionId: nil, isError: true)
        }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()

        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let text = (obj["result"] as? String) ?? (obj["error"] as? String) ?? "(no result)"
            let sid = obj["session_id"] as? String
            let isErr = (obj["is_error"] as? Bool) ?? false
            return ChatTurnResult(text: text, sessionId: sid, isError: isErr)
        }
        let errStr = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "unknown error"
        return ChatTurnResult(text: "claude error: \(errStr)", sessionId: nil, isError: true)
    }
}
