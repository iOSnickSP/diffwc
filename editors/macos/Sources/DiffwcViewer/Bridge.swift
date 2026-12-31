import Foundation

// Sidecar state next to a .diffwc: .diffwc-session/bridge.json
// Holds the app's own Claude thread id so chats continue across turns.
enum Bridge {
    static func dir(forDiffwc path: String) -> String {
        let d = (path as NSString).deletingLastPathComponent
        return (d as NSString).appendingPathComponent(".diffwc-session")
    }

    static func load(diffwcPath: String) -> String? {
        let f = (dir(forDiffwc: diffwcPath) as NSString).appendingPathComponent("bridge.json")
        guard let data = FileManager.default.contents(atPath: f),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return obj["threadId"] as? String
    }

    static func save(threadId: String, diffwcPath: String) {
        let dirPath = dir(forDiffwc: diffwcPath)
        try? FileManager.default.createDirectory(atPath: dirPath, withIntermediateDirectories: true)
        let f = (dirPath as NSString).appendingPathComponent("bridge.json")
        let obj: [String: Any] = ["threadId": threadId, "diffwcPath": diffwcPath]
        if let data = try? JSONSerialization.data(withJSONObject: obj, options: .prettyPrinted) {
            try? data.write(to: URL(fileURLWithPath: f))
        }
    }
}
