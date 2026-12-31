import XCTest
@testable import DiffwcViewer

final class BridgeTests: XCTestCase {
    func testThreadsAreKeptPerFile() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let a = dir.appendingPathComponent("a.diffwc").path
        let b = dir.appendingPathComponent("b.diffwc").path

        Bridge.save(threadId: "A", diffwcPath: a)
        XCTAssertNil(Bridge.load(diffwcPath: b))
        Bridge.save(threadId: "B", diffwcPath: b)
        XCTAssertEqual(Bridge.load(diffwcPath: a), "A")
        XCTAssertEqual(Bridge.load(diffwcPath: b), "B")
    }
}
