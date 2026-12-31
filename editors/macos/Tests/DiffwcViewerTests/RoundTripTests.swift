import XCTest
@testable import DiffwcViewer

final class RoundTripTests: XCTestCase {
    private func assertRoundTrips(_ text: String, line: UInt = #line) {
        XCTAssertEqual(Writer.serialize(Parser.parse(text)), text, line: line)
    }

    func testSampleIsUnchanged() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let sample = root.appendingPathComponent("examples/sample.diffwc")
        assertRoundTrips(try String(contentsOf: sample, encoding: .utf8))
    }

    func testFileCommentBeforePathHeaderStaysThere() {
        assertRoundTrips("#!diffwc v1\n#% [note] file\n--- a/x\n+++ b/x\n@@ -1 +1 @@\n-a\n+b\n")
    }

    func testMultilineAndUntaggedComments() {
        assertRoundTrips("#!diffwc v1\ndiff --git a/x b/x\n#% [risk] one\n#%\n#% two\n@@ -1 +1 @@\n#% plain\n-a\n+b\n")
    }

    func testKeyValueCommentInsideDiffIsNotMetadata() {
        let text = "#!diffwc v1\n#% title: t\ndiff --git a/x b/x\n#% Reason: because\n@@ -1 +1 @@\n-a\n+b\n"
        XCTAssertEqual(Parser.parse(text).meta.count, 1)
        assertRoundTrips(text)
    }

    func testCRLFContentAndMissingFinalNewline() {
        assertRoundTrips("#!diffwc v1\ndiff --git a/x b/x\n@@ -1 +1 @@\n-a\r\n+b\r\n\\ No newline at end of file")
    }

    func testDashDashContentInsideHunkIsADeletion() {
        let doc = Parser.parse("--- a/q.sql\n+++ b/q.sql\n@@ -1,2 +1 @@\n--- old note\n select 1;\n--- a/r.sql\n+++ b/r.sql\n@@ -1 +1 @@\n-a\n+b\n")
        XCTAssertEqual(doc.rows[3].kind, .del)
        XCTAssertEqual(doc.rows[4].oldLine, 2)
        XCTAssertEqual(doc.rows[5].kind, .meta)
        XCTAssertEqual(doc.rows.last { $0.kind == .add }?.file, "r.sql")
    }
}
