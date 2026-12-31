import XCTest
@testable import DiffwcViewer

@MainActor
final class StoreTests: XCTestCase {
    private var dir: URL!
    private let text = """
    #!diffwc v1
    #% title: t
    #% [note] about x
    diff --git a/x b/x
    --- a/x
    +++ b/x
    #% [risk] first
    @@ -1 +1 @@
    -a
    #% [note] line
    +b
    #% [risk] about y
    diff --git a/dir/y b/dir/y
    --- a/dir/y
    +++ b/dir/y
    #% [note] y
    @@ -1 +1 @@
    -c
    +d

    """

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    private func write(_ s: String, _ name: String = "a.diffwc") throws -> String {
        let url = dir.appendingPathComponent(name).standardizedFileURL
        try s.write(to: url, atomically: true, encoding: .utf8)
        return url.path
    }

    private func read(_ path: String) throws -> String { try String(contentsOfFile: path, encoding: .utf8) }

    // Any question that a test does not expect fails it.
    private func store(_ path: String) -> DocumentStore {
        let s = DocumentStore()
        s.prompts.unsaved = { _ in XCTFail("unexpected question"); return .cancel }
        s.prompts.conflict = { _ in XCTFail("unexpected question"); return .cancel }
        s.prompts.saveURL = { _ in XCTFail("unexpected question"); return nil }
        s.prompts.error = { XCTFail($0) }
        XCTAssertTrue(s.load(path: path))
        return s
    }

    private func edit(_ s: DocumentStore, _ rowID: Int, _ text: String) {
        s.beginEditing(rowID: rowID, commentID: s.row(rowID)!.comments[0].id)
        s.draft!.text = text
    }

    func testSaveKeepsATextThatIsStillBeingEdited() throws {
        let path = try write(text)
        let s = store(path)
        edit(s, 3, "changed")
        XCTAssertTrue(s.hasUnsavedEdits)
        XCTAssertTrue(s.save())
        XCTAssertEqual(try read(path), text.replacingOccurrences(of: "first", with: "changed"))
        XCTAssertFalse(s.hasUnsavedEdits)
    }

    func testSaveAsksBeforeOverwritingAnotherProgramsChange() throws {
        let path = try write(text)
        let s = store(path)
        edit(s, 3, "mine")
        let theirs = text.replacingOccurrences(of: "about y", with: "theirs")
        _ = try write(theirs)

        s.prompts.conflict = { _ in .cancel }
        XCTAssertFalse(s.save())
        XCTAssertEqual(try read(path), theirs)
        XCTAssertTrue(s.isDirty)

        let copy = dir.appendingPathComponent("copy.diffwc")
        s.prompts.conflict = { _ in .saveAs }
        s.prompts.saveURL = { _ in copy }
        XCTAssertTrue(s.save())
        XCTAssertEqual(try read(path), theirs)
        XCTAssertTrue(try read(copy.path).contains("[risk] mine"))
        XCTAssertEqual(s.filename, "copy.diffwc")
    }

    func testCleanDocumentFollowsTheFile() throws {
        let path = try write(text)
        let s = store(path)
        s.goToRisk(forward: true)
        let id = s.row(3)!.comments[0].id
        _ = try write(text.replacingOccurrences(of: "about y", with: "theirs, longer"))
        s.checkDisk()
        XCTAssertEqual(s.row(6)!.comments[0].text, "theirs, longer")
        XCTAssertEqual(s.row(3)!.comments[0].id, id)
        XCTAssertEqual(s.cursor, 3)
        XCTAssertFalse(s.changedOnDisk)
    }

    func testEditedDocumentIsNotReplacedByTheFile() throws {
        let path = try write(text)
        let s = store(path)
        edit(s, 3, "mine")
        _ = try write(text.replacingOccurrences(of: "about y", with: "theirs, longer"))
        s.checkDisk()
        XCTAssertTrue(s.changedOnDisk)
        XCTAssertEqual(s.draft?.text, "mine")
        XCTAssertEqual(s.row(6)!.comments[0].text, "about y")
        s.reloadDiscardingEdits()
        XCTAssertFalse(s.changedOnDisk)
        XCTAssertFalse(s.hasUnsavedEdits)
        XCTAssertEqual(s.row(6)!.comments[0].text, "theirs, longer")
    }

    func testOpeningAnotherFileAsksAboutEdits() throws {
        let path = try write(text)
        let other = try write(text, "b.diffwc")
        let s = store(path)
        edit(s, 3, "mine")
        s.prompts.unsaved = { _ in .cancel }
        XCTAssertFalse(s.open(path: other))
        XCTAssertEqual(s.path, path)
        XCTAssertEqual(s.draft?.text, "mine")
        s.prompts.unsaved = { _ in .discard }
        XCTAssertTrue(s.open(path: other))
        XCTAssertEqual(s.path, other)
        XCTAssertFalse(s.hasUnsavedEdits)
        XCTAssertEqual(try read(path), text)
    }

    func testFailedOpenKeepsTheCurrentDocumentAndItsEdits() throws {
        let s = store(try write(text))
        edit(s, 3, "mine")
        var message = ""
        s.prompts.unsaved = { _ in .discard }
        s.prompts.error = { message = $0 }
        XCTAssertFalse(s.open(path: dir.appendingPathComponent("missing").path))
        XCTAssertTrue(message.contains("missing"))
        XCTAssertTrue(s.hasUnsavedEdits)
    }

    func testCancelledOrEmptyNewCommentLeavesNoTrace() throws {
        let s = store(try write(text))
        s.addComment(toRow: 4)
        s.cancelEditing()
        XCTAssertFalse(s.isDirty)
        s.addComment(toRow: 4)
        s.finishEditing()
        XCTAssertFalse(s.isDirty)
        XCTAssertTrue(s.row(4)!.comments.isEmpty)
    }

    func testMultilineTextReadsBackAsOneComment() throws {
        let path = try write(text)
        let s = store(path)
        edit(s, 0, "one\n[risk] two\nReason: three\n\nfour")
        XCTAssertTrue(s.save())
        let doc = Parser.parse(try read(path))
        XCTAssertEqual(doc.meta.count, 1)
        XCTAssertEqual(doc.rows[0].comments.count, 1)
        XCTAssertEqual(doc.rows[0].comments[0].text, "one\n [risk] two\n Reason: three\n\nfour")
        XCTAssertEqual(Writer.serialize(doc), try read(path))
    }

    func testRiskNavigationWraps() throws {
        let s = store(try write(text))
        XCTAssertEqual(s.riskRows, [3, 6])
        s.goToRisk(forward: true); XCTAssertEqual(s.riskPosition, 0)
        s.goToRisk(forward: true); XCTAssertEqual(s.riskPosition, 1)
        s.goToRisk(forward: true); XCTAssertEqual(s.riskPosition, 0)
        s.goToRisk(forward: false); XCTAssertEqual(s.riskPosition, 1)
        // From a chosen file, "next" starts at that file.
        s.jump(to: s.files[0].id)
        s.goToRisk(forward: true); XCTAssertEqual(s.riskPosition, 0)
    }

    func testFilesAndTheirRisks() throws {
        let s = store(try write(text))
        XCTAssertEqual(s.files.map(\.path), ["x", "dir/y"])
        XCTAssertEqual(s.files.map(\.risks), [1, 1])
        XCTAssertEqual(s.files.map(\.comments), [3, 2])
    }

    func testFilesWithoutGitHeadersAndDeletedFiles() {
        let plain = Parser.parse("--- a/q\n+++ b/q\n@@ -1 +1 @@\n-a\n+b\n--- a/gone\t2020\n+++ /dev/null\n@@ -1 +0,0 @@\n-a\n")
        XCTAssertEqual(plain.files.map(\.path), ["q", "gone"])
        let git = Parser.parse("diff --git a/gone b/gone\ndeleted file mode 100644\n--- a/gone\n+++ /dev/null\n@@ -1 +0,0 @@\n-a\n")
        XCTAssertEqual(git.files.map(\.path), ["gone"])
    }
}
