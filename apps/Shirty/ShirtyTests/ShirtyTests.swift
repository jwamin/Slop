import XCTest
import CoreData
@testable import Shirty

final class ShirtyTests: XCTestCase {

    func testDesignJSONRoundTrip() throws {
        var design = Design(name: "Test", shirtColor: RGBAColor(red: 0.1, green: 0.2, blue: 0.3))
        design.add(Layer(content: .text(TextSpec(string: "Hi"))), to: .front)
        design.add(Layer(content: .svg(assetID: UUID())), to: .leftSleeve)
        let data = try JSONEncoder().encode(design)
        XCTAssertEqual(try JSONDecoder().decode(Design.self, from: data), design)
    }

    func testLayerReorderAndRemove() {
        var design = Design()
        let a = Layer(content: .text(TextSpec(string: "A")))
        let b = Layer(content: .text(TextSpec(string: "B")))
        design.add(a, to: .back)
        design.add(b, to: .back)
        design.moveLayer(id: a.id, in: .back, to: 99)
        XCTAssertEqual(design.layers(in: .back).map(\.id), [b.id, a.id])
        design.removeLayer(id: b.id, from: .back)
        XCTAssertEqual(design.layers(in: .back).map(\.id), [a.id])
        XCTAssertTrue(design.layers(in: .front).isEmpty)
    }

    @MainActor
    func testRecordPersistsDesign() throws {
        let context = PersistenceController(inMemory: true).container.viewContext
        let record = DesignRecord.create(in: context, design: Design(name: "Saved", shirtColor: .black))
        try context.save()
        XCTAssertEqual(record.design.name, "Saved")
        XCTAssertEqual(record.design.shirtColor, .black)
        XCTAssertEqual(record.duplicate().design.name, "Saved Copy")
    }

    func testPrintAreaFramesFitInsideShirtBox() {
        let box = CGSize(width: 1000, height: 1000 * ShirtTemplate.aspectHeightOverWidth)
        let bounds = CGRect(origin: .zero, size: box)
        for area in Area.allCases {
            let f = ShirtTemplate.frame(for: area, in: box)
            XCTAssertTrue(bounds.contains(f), "\(area) outside shirt box")
            XCTAssertEqual(f.width / f.height, ShirtTemplate.aspect(for: area), accuracy: 0.001)
        }
    }

    @MainActor
    func testProjectsAndTagsAreOptional() throws {
        let context = PersistenceController(inMemory: true).container.viewContext
        let loose = DesignRecord.create(in: context)
        let capsule = ProjectRecord.create(in: context, name: "Summer")
        let filed = DesignRecord.create(in: context, design: Design(tags: ["logo"]))
        filed.project = capsule
        try context.save()
        XCTAssertNil(loose.project)
        XCTAssertEqual(capsule.designs?.count, 1)
        context.delete(capsule)
        try context.save()
        XCTAssertNil(filed.project)           // design survives project deletion
        XCTAssertEqual(filed.design.tags, ["logo"])
    }
}
