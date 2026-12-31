import Foundation

// Sidecar state next to a .diffwc: .diffwc-session/bridge.json
// Holds the app's own Claude thread ids so chats continue across turns.
enum Bridge {
    static func dir(forDiffwc path: String) -> String {
        let d = (path as NSString).deletingLastPathComponent
        return (d as NSString).appendingPathComponent(".diffwc-session")
    }

    private static func file(_ diffwcPath: String) -> String {
        (dir(forDiffwc: diffwcPath) as NSString).appendingPathComponent("bridge.json")
    }

    // One thread per .diffwc, keyed by file name.
    private static func threads(_ diffwcPath: String) -> [String: String] {
        guard let data = FileManager.default.contents(atPath: file(diffwcPath)),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        if let t = obj["threads"] as? [String: String] { return t }
        // 0.2.0 kept a single thread per folder.
        guard let id = obj["threadId"] as? String, let p = obj["diffwcPath"] as? String else { return [:] }
        return [(p as NSString).lastPathComponent: id]
    }

    static func load(diffwcPath: String) -> String? {
        threads(diffwcPath)[(diffwcPath as NSString).lastPathComponent]
    }

    static func save(threadId: String, diffwcPath: String) {
        var all = threads(diffwcPath)
        all[(diffwcPath as NSString).lastPathComponent] = threadId
        try? FileManager.default.createDirectory(atPath: dir(forDiffwc: diffwcPath), withIntermediateDirectories: true)
        if let data = try? JSONSerialization.data(withJSONObject: ["threads": all], options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: URL(fileURLWithPath: file(diffwcPath)))
        }
    }
}
