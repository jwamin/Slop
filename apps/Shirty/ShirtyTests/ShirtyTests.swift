import XCTest
import CoreData
import ImageIO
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
        for style in ShirtStyle.allCases {
            let box = CGSize(width: 1000, height: 1000 * ShirtTemplate.aspectHeightOverWidth(for: style))
            let bounds = CGRect(origin: .zero, size: box)
            for area in ShirtTemplate.areas(for: style) {
                let f = ShirtTemplate.frame(for: area, in: box, style: style)
                XCTAssertTrue(bounds.contains(f), "\(style) \(area) outside shirt box")
                XCTAssertEqual(f.width / f.height, ShirtTemplate.aspect(for: area, style: style), accuracy: 0.001)
            }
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

final class AssetAndLayerTests: XCTestCase {
    @MainActor
    func testAssetStoreRoundTrip() throws {
        let store = AssetStore(context: PersistenceController(inMemory: true).container.viewContext)
        let id = try store.save(Data([1, 2, 3]))
        XCTAssertEqual(store.data(for: id), Data([1, 2, 3]))
        XCTAssertNil(store.image(for: id))          // not an image
        XCTAssertNil(store.data(for: UUID()))
    }

    func testMutateAndDuplicateLayer() {
        var design = Design()
        let layer = Layer(content: .text(TextSpec(string: "A")))
        design.add(layer, to: .front)
        design.mutateLayer(id: layer.id, in: .front) { $0.transform.rotation = 45 }
        XCTAssertEqual(design.layer(id: layer.id, in: .front)?.transform.rotation, 45)
        let copy = design.duplicateLayer(id: layer.id, in: .front)
        XCTAssertNotNil(copy)
        XCTAssertEqual(design.layers(in: .front).count, 2)
        XCTAssertEqual(design.layers(in: .front)[1].id, copy)
        XCTAssertEqual(5.clamped(0...3), 3)
    }

    static let sampleSVG = Data("""
    <svg xmlns="http://www.w3.org/2000/svg" width="100" height="60" viewBox="0 0 100 60">
      <rect width="100" height="60" fill="#e33"/><circle cx="50" cy="30" r="20" fill="white"/></svg>
    """.utf8)

    @MainActor
    func testSVGImportAndRaster() throws {
        XCTAssertTrue(AssetStore.isSVG(Self.sampleSVG))
        XCTAssertFalse(AssetStore.isSVG(Data([0x89, 0x50, 0x4E, 0x47])))
        let store = AssetStore(context: PersistenceController(inMemory: true).container.viewContext)
        let id = try store.save(Self.sampleSVG)
        let small = try XCTUnwrap(store.svgImage(for: id, pixelWidth: 100))
        let big = try XCTUnwrap(store.svgImage(for: id, pixelWidth: 1000))
        XCTAssertEqual(small.size.width / small.size.height, 100.0 / 60.0, accuracy: 0.05)
        XCTAssertGreaterThan(big.size.width, small.size.width)
        XCTAssertEqual(AssetStore.bucket(1000), 1024)
    }

    @MainActor
    func testExportPixelSizesAndTransparency() throws {
        var design = Design(name: "A/B: test", shirtColor: .black)
        design.add(Layer(content: .text(TextSpec(string: "Hi", color: .white))), to: .front)

        let data = try XCTUnwrap(Exporter.areaPNG(design: design, area: .leftSleeve))
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        XCTAssertEqual(image.width, 1200)
        XCTAssertEqual(image.height, 1200)
        XCTAssertTrue(image.alphaInfo != .none && image.alphaInfo != .noneSkipFirst && image.alphaInfo != .noneSkipLast)

        // Empty area is fully transparent (shirt colour is NOT baked into print art).
        var pixel = [UInt8](repeating: 0, count: 4)
        let ctx = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: 1200, height: 1200))
        XCTAssertEqual(pixel[3], 0)

        let urls = try Exporter.exportAll(design: design)
        XCTAssertEqual(urls.count, 5)   // four mockups + front print
        XCTAssertTrue(urls.allSatisfy { $0.lastPathComponent.hasPrefix("A-B- test") })
    }

    func testStyleRoundTripAndLegacyDecode() throws {
        let babydoll = Design(name: "B", style: .babydoll)
        let data = try JSONEncoder().encode(babydoll)
        XCTAssertEqual(try JSONDecoder().decode(Design.self, from: data).style, .babydoll)

        // Designs saved before `style`/`tags` existed must still load.
        let legacy = Data(#"{"name":"Old","shirtColor":{"red":1,"green":0,"blue":0,"alpha":1},"layers":[]}"#.utf8)
        let old = try JSONDecoder().decode(Design.self, from: legacy)
        XCTAssertEqual(old.name, "Old")
        XCTAssertEqual(old.style, .classic)
        XCTAssertEqual(old.tags, [])
    }

    @MainActor
    func testBabydollExportUsesStyleSizes() throws {
        let design = Design(style: .babydoll)
        let data = try XCTUnwrap(Exporter.areaPNG(design: design, area: .rightSleeve))
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        XCTAssertEqual(image.width, 900)
        XCTAssertNotEqual(ShirtTemplate.aspectHeightOverWidth(for: .babydoll), ShirtTemplate.aspectHeightOverWidth(for: .classic))
    }

    func testSleeveSlotsMirrorBetweenFrontAndBack() {
        XCTAssertEqual(ShirtTemplate.slot(for: .leftSleeve, side: .front), .viewerRight)
        XCTAssertEqual(ShirtTemplate.slot(for: .leftSleeve, side: .back), .viewerLeft)
        XCTAssertNil(ShirtTemplate.slot(for: .front, side: .front))
        XCTAssertNil(ShirtTemplate.slot(for: .leftSleeve, side: .left))
        for style in ShirtStyle.allCases {
            // Sleeve prints turn to follow the sleeve: opposite directions on each side.
            XCTAssertEqual(ShirtTemplate.sleeveRotation(slot: .viewerLeft, style: style),
                           -ShirtTemplate.sleeveRotation(slot: .viewerRight, style: style))
        }
    }

    @MainActor
    func testExportIncludesAllFourMockupViews() throws {
        let urls = try Exporter.exportAll(design: Design(name: "V"))
        XCTAssertEqual(urls.map(\.lastPathComponent).sorted(),
                       ["V-mockup-back.png", "V-mockup-front.png", "V-mockup-left.png", "V-mockup-right.png"])
    }

    func testHistoryCoalescesRapidEditsAndUndoRedo() {
        var history = DesignHistory()
        let t0 = Date()
        let a = Design(name: "a"), b = Design(name: "b"), c = Design(name: "c")
        history.record(previous: a, at: t0)                      // start of a drag
        history.record(previous: b, at: t0.addingTimeInterval(0.1))   // same gesture: coalesced
        XCTAssertEqual(history.undoStack.count, 1)
        history.record(previous: b, at: t0.addingTimeInterval(2))     // new edit
        XCTAssertEqual(history.undoStack.count, 2)

        XCTAssertEqual(history.undo(current: c)?.name, "b")
        XCTAssertTrue(history.canRedo)
        XCTAssertEqual(history.redo(current: b)?.name, "c")
        history.record(previous: c, at: t0.addingTimeInterval(5))
        XCTAssertFalse(history.canRedo)                             // new edit clears redo
        var empty = DesignHistory()
        XCTAssertNil(empty.undo(current: a))
    }
}
