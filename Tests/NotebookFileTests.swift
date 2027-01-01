import XCTest
@testable import KitCore

final class NotebookFileTests: XCTestCase {
    private func newFile() -> NotebookFile {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        addTeardownBlock {
            if FileManager.default.fileExists(atPath: directory.path) {
                try FileManager.default.removeItem(at: directory)
            }
        }
        return NotebookFile(url: directory.appendingPathComponent("test.json"))
    }

    func testReopenSnapshotWithPreviousPlanAndPhoto() throws {
        let file = newFile()
        let data = Data([0, 1, 2, 3])
        var kit = Kit(name: "Tug", focus: "Deck")
        kit.save(Entry(part: "Deck", photo: data, next: "Fit railings"))
        kit.save(Entry(part: "Deck", photo: data))
        XCTAssertFalse(file.exists)
        try file.save(Notebook(kits: [kit]))
        let reopened = try NotebookFile(url: file.url).load { $0 == data }
        XCTAssertEqual(reopened.current?.plan, "Fit railings")
        XCTAssertEqual(reopened.current?.pair("Deck")?.after.photo, data)
    }

    func testRejectedWriteKeepsEarlierBytes() throws {
        let file = newFile()
        let original = Notebook(kits: [Kit(name: "Harbor", focus: "Base")])
        try file.save(original)
        let bytes = try Data(contentsOf: file.url)
        var invalid = original
        invalid.selected = UUID()
        XCTAssertThrowsError(try file.save(invalid))
        XCTAssertEqual(try Data(contentsOf: file.url), bytes)
        XCTAssertEqual(try file.load { _ in true }, original)
    }

    func testRestoringOverUnreadableFileKeepsRecoveryCopy() throws {
        let file = newFile()
        try file.save(Notebook())
        let bad = Data("incomplete".utf8)
        try bad.write(to: file.url)
        XCTAssertThrowsError(try file.load { _ in true })
        XCTAssertEqual(try Data(contentsOf: file.url), bad)
        let valid = Notebook(kits: [Kit(name: "Sloop", focus: "Hull")])
        try file.save(valid, preserveUnreadable: true)
        let files = try FileManager.default.contentsOfDirectory(at: file.url.deletingLastPathComponent(),
                                                                includingPropertiesForKeys: nil)
        let copy = try XCTUnwrap(files.first(where: { $0.lastPathComponent.hasPrefix("unreadable-") }))
        XCTAssertEqual(try Data(contentsOf: copy), bad)
        XCTAssertEqual(try file.load { _ in true }, valid)
    }
}
