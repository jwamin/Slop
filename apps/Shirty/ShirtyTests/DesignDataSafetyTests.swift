import XCTest
import CoreData
@testable import Shirty

final class DesignDataSafetyTests: XCTestCase {
    @MainActor
    private func makeRecord() -> (DesignRecord, NSManagedObjectContext) {
        let context = PersistenceController(inMemory: true).container.viewContext
        let record = DesignRecord(context: context)
        record.id = UUID()
        return (record, context)
    }

    @MainActor
    func testValidJSONRoundTrips() throws {
        let (record, context) = makeRecord()
        XCTAssertTrue(record.save(design: Design(name: "A", shirtColor: .black)))
        try context.save()
        XCTAssertEqual(record.loadDesign(), .design(Design(name: "A", shirtColor: .black)))
        XCTAssertEqual(record.design.name, "A")
    }

    @MainActor
    func testUndecodableJSONIsNeverOverwritten() throws {
        let (record, context) = makeRecord()
        let garbage = Data("{\"name\": 42, \"layers\": [oops".utf8)
        record.designJSON = garbage
        record.name = "Keep"
        let stamp = Date(timeIntervalSince1970: 1000)
        record.updatedAt = stamp
        XCTAssertEqual(record.loadDesign(), .undecodable)
        XCTAssertTrue(record.isDesignUndecodable)

        XCTAssertFalse(record.save(design: Design(name: "Overwrite")))
        record.design = Design(name: "Overwrite via setter")
        try context.save()

        XCTAssertEqual(record.designJSON, garbage)
        XCTAssertEqual(record.name, "Keep")
        XCTAssertEqual(record.updatedAt, stamp)
    }

    @MainActor
    func testWellFormedButWrongShapeIsUndecodable() {
        let (record, _) = makeRecord()
        record.designJSON = Data("{\"layers\": 5}".utf8)
        XCTAssertEqual(record.loadDesign(), .undecodable)
    }

    @MainActor
    func testNilAndEmptyJSONLoadEmptyAndSave() throws {
        let (record, context) = makeRecord()
        XCTAssertEqual(record.loadDesign(), .empty)
        XCTAssertTrue(record.save(design: Design(name: "Fresh")))
        XCTAssertEqual(record.loadDesign(), .design(Design(name: "Fresh")))

        let (other, _) = makeRecord()
        other.designJSON = Data()
        XCTAssertEqual(other.loadDesign(), .empty)
        XCTAssertTrue(other.save(design: Design(name: "Fresh2")))
        XCTAssertEqual(other.design.name, "Fresh2")
        try context.save()
    }

    @MainActor
    func testExplicitResetOverwrites() {
        let (record, _) = makeRecord()
        record.designJSON = Data("garbage".utf8)
        record.resetDesign(to: Design(name: "Reset"))
        XCTAssertEqual(record.loadDesign(), .design(Design(name: "Reset")))
        XCTAssertTrue(record.save(design: Design(name: "After")))
    }

    @MainActor
    func testOldFormatMissingFieldsStillDecodes() {
        let (record, _) = makeRecord()
        record.designJSON = Data("{\"name\":\"Old\"}".utf8)
        XCTAssertEqual(record.loadDesign(), .design(Design(name: "Old")))
        XCTAssertTrue(record.save(design: Design(name: "Old2")))
    }

    @MainActor
    func testUnknownStyleIsReadableNotUndecodable() throws {
        let (record, _) = makeRecord()
        var original = Design(name: "Future", style: .classic)
        original.add(Layer(content: .text(TextSpec(string: "Hi"))), to: .front)
        let data = try JSONEncoder().encode(original)
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        obj["style"] = "hologram"
        record.designJSON = try JSONSerialization.data(withJSONObject: obj)

        guard case .design(let d) = record.loadDesign() else { return XCTFail("should decode") }
        XCTAssertEqual(d.style, .classic)
        XCTAssertEqual(d.layers(in: .front).count, 1)
    }

    @MainActor
    func testDuplicateOfUndecodableKeepsBytesAndStaysProtected() throws {
        let (record, context) = makeRecord()
        let garbage = Data("{broken".utf8)
        record.designJSON = garbage
        record.name = "Orig"
        let copy = record.duplicate()
        try context.save()

        XCTAssertEqual(copy.designJSON, garbage)
        XCTAssertEqual(copy.loadDesign(), .undecodable)
        XCTAssertEqual(copy.name, "Orig Copy")
        XCTAssertEqual(record.designJSON, garbage)
        XCTAssertEqual(record.name, "Orig")
        XCTAssertFalse(copy.save(design: Design(name: "X")))
        XCTAssertEqual(copy.designJSON, garbage)
    }
}
