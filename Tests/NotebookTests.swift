import XCTest
@testable import KitCore

final class NotebookTests: XCTestCase {
    private let image = Data([1, 2, 3])
    private let origin = Date(timeIntervalSinceReferenceDate: 1234567)
    private func shot(_ second: Int, part: String = "Hull", mm: Double? = nil) -> Entry {
        Entry(part: part, date: origin.addingTimeInterval(Double(second)), photo: image, mm: mm)
    }

    func testFirstPhotoStartsBuild() {
        var kit = Kit(name: "Tug", focus: "Hull")
        kit.save(shot(1))
        XCTAssertEqual(kit.stage, .active)
        XCTAssertNil(kit.pair("Hull"))
        XCTAssertEqual(kit.missing, ["Hull"])
        kit.stage = .finished
        kit.save(shot(2))
        XCTAssertEqual(kit.stage, .finished)
    }

    func testPartsDoNotCrossAndTextIsNotAPhoto() throws {
        var kit = Kit(name: "Tug", focus: "Hull")
        let a = shot(1, mm: 110)
        let b = shot(3, mm: 112.25)
        kit.save(a)
        kit.save(shot(2, part: "Deck"))
        kit.save(b)
        kit.save(Entry(part: "Hull", memo: "Next coat"))
        let pair = try XCTUnwrap(kit.pair("Hull"))
        XCTAssertEqual(pair.before.id, a.id)
        XCTAssertEqual(pair.after.id, b.id)
        XCTAssertEqual(pair.change, 2.25)
        XCTAssertEqual(kit.missing, ["Deck"])
        XCTAssertEqual(kit.pairs.count, 1)
    }

    func testBackfillKeepsPinAndRemovingBaselineRepairsIt() throws {
        var kit = Kit(name: "Tug", focus: "Hull")
        let baseline = shot(3, mm: 40), later = shot(4, mm: 39), early = shot(1)
        kit.save(baseline)
        kit.save(later)
        XCTAssertTrue(kit.pin(baseline.id, for: "Hull"))
        XCTAssertFalse(kit.pin(later.id, for: "Hull"))
        XCTAssertFalse(kit.pin(baseline.id, for: "Deck"))
        kit.save(early)
        XCTAssertEqual(kit.entries.map(\.id), [early.id, baseline.id, later.id])
        XCTAssertEqual(kit.pair("Hull")?.change, -1)
        kit.remove(baseline.id)
        XCTAssertTrue(kit.pins.isEmpty)
        XCTAssertEqual(kit.pair("Hull")?.before.id, early.id)
        XCTAssertNil(kit.pair("Hull")?.change)
        XCTAssertNoThrow(try Notebook(kits: [kit]).validated())
    }

    func testCorrectionReusesIdentityAndMovesPhoto() {
        var kit = Kit(name: "Tug", focus: "Hull")
        var entry = shot(1)
        kit.save(entry)
        kit.save(shot(2))
        XCTAssertTrue(kit.pin(entry.id, for: "Hull"))
        entry.part = "Deck"
        entry.minutes = 42
        entry.paint = "3:1"
        kit.save(entry)
        XCTAssertEqual(kit.entries.count, 2)
        XCTAssertEqual(kit.totalMinutes, 42)
        XCTAssertEqual(kit.photos("Deck").first?.paint, "3:1")
        XCTAssertEqual(kit.photos("Hull").count, 1)
        XCTAssertTrue(kit.pins.isEmpty)
    }

    func testLatestExplicitPlanWinsAcrossBackfillAndQuickEntry() {
        var kit = Kit(name: "Tug", focus: "Hull")
        var current = shot(3)
        current.next = "Paint"
        kit.save(current)
        kit.save(shot(4))
        var old = shot(1)
        old.next = "Sand"
        kit.save(old)
        XCTAssertEqual(kit.plan, "Paint")
        var finished = shot(5)
        finished.next = ""
        kit.save(finished)
        XCTAssertEqual(kit.plan, "")
        kit.remove(finished.id)
        XCTAssertEqual(kit.plan, "Paint")
    }

    func testRoundTripIncludesPhotosPinsAndSteps() throws {
        var kit = Kit(name: "港", scale: "1:72", focus: "Hull")
        kit.steps = [Step("Seal", done: true), Step("Paint")]
        kit.save(shot(1))
        kit.save(shot(2))
        XCTAssertTrue(kit.pin(kit.entries[0].id, for: "Hull"))
        let book = Notebook(kits: [kit])
        let result = try Notebook.decode(book.encoded(), photoOK: { $0 == self.image })
        XCTAssertEqual(result, book)
        XCTAssertEqual(result.current?.doneCount, 1)
        XCTAssertEqual(result.current?.pair("Hull")?.after.photo, image)
    }

    func testMalformedVersionAndInvalidPhotoRejected() throws {
        var kit = Kit(name: "Tug", focus: "Hull")
        kit.save(shot(1))
        let data = try Notebook(kits: [kit]).encoded()
        XCTAssertThrowsError(try Notebook.decode(Data(data.dropLast())))
        XCTAssertThrowsError(try Notebook.decode(data, photoOK: { _ in false }))
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json["version"] = 23
        XCTAssertThrowsError(try Notebook.decode(JSONSerialization.data(withJSONObject: json)))
        XCTAssertEqual(try Notebook.decode(data).current, kit)
    }

    func testDuplicateIdentityAndOrphanSelectionRejected() throws {
        let kit = Kit(name: "Tug", focus: "Hull")
        XCTAssertThrowsError(try Notebook(kits: [kit, kit]).encoded())
        var book = Notebook(kits: [kit])
        book.selected = UUID()
        XCTAssertThrowsError(try book.encoded())
        var other = Kit(name: "Tug", focus: "Hull")
        let step = Step("Mask")
        other.steps = [step, step]
        XCTAssertThrowsError(try Notebook(kits: [other]).encoded())
    }

    func testBadDimensionsAndInvalidTimeNeverEncode() {
        var kit = Kit(name: "Tug", focus: "Hull")
        var entry = shot(1, mm: -1)
        kit.save(entry)
        XCTAssertThrowsError(try Notebook(kits: [kit]).encoded())
        entry.mm = 0
        entry.minutes = 1441
        kit.save(entry)
        XCTAssertThrowsError(try Notebook(kits: [kit]).encoded())
        entry.minutes = 1440
        kit.save(entry)
        XCTAssertNoThrow(try Notebook(kits: [kit]).encoded())
    }

    func testSameNamedKitsRemainSeparateAndDeletionCanBeUndone() throws {
        var first = Kit(name: "Tug", focus: "Hull")
        first.save(shot(1))
        let second = Kit(name: "Tug", focus: "Hull")
        var book = Notebook(kits: [first, second])
        let previous = book
        book.delete(first.id)
        XCTAssertEqual(book.current?.id, second.id)
        XCTAssertEqual(book.current?.entries.count, 0)
        book = previous
        XCTAssertEqual(book.current, first)
        book.delete(second.id)
        book.delete(first.id)
        XCTAssertNil(book.current)
        XCTAssertEqual(try Notebook.decode(book.encoded()), Notebook())
    }

    func testEqualTimestampKeepsOriginalCaptureOrder() {
        var kit = Kit(name: "Tug", focus: "Hull")
        let a = shot(1), b = shot(1)
        kit.save(a)
        kit.save(b)
        XCTAssertEqual(kit.pair("Hull")?.before.id, a.id)
        XCTAssertEqual(kit.pair("Hull")?.after.id, b.id)
    }

    func testUnphotographedPartsSurviveSwitchingAndBackup() throws {
        var kit = Kit(name: "Tug", focus: "Hull")
        kit.selectPart("  Deck ")
        kit.selectPart("Deck")
        kit.selectPart("Cabin")
        kit.save(shot(1))
        let book = try Notebook.decode(Notebook(kits: [kit]).encoded())
        var reopened = try XCTUnwrap(book.current)
        XCTAssertEqual(reopened.missing, ["Hull", "Deck", "Cabin"])
        reopened.removeEmptyPart("Hull")
        XCTAssertEqual(reopened.photos("Hull").count, 1)
        reopened.removeEmptyPart("Deck")
        XCTAssertEqual(reopened.parts, ["Hull", "Cabin"])
    }
}
