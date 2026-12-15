import CoreData
import SwiftUI
import SwiftDraw
#if canImport(UIKit)
import UIKit
typealias PlatformImage = UIImage
extension Image { init(platform: PlatformImage) { self.init(uiImage: platform) } }
#else
import AppKit
typealias PlatformImage = NSImage
extension Image { init(platform: PlatformImage) { self.init(nsImage: platform) } }
#endif

/// Imported images and SVGs, stored as `AssetRecord`s so they sync through
/// CloudKit together with the designs that reference them. Designs hold only
/// the asset id, so duplicating a design never copies asset data.
@MainActor
final class AssetStore {
    static let shared = AssetStore(context: PersistenceController.shared.container.viewContext)

    private let context: NSManagedObjectContext
    private let cache = NSCache<NSUUID, PlatformImage>()
    private let svgCache = NSCache<NSUUID, SVGBox>()
    private let svgImageCache = NSCache<NSString, PlatformImage>()

    private final class SVGBox { let svg: SVG; init(_ s: SVG) { svg = s } }

    init(context: NSManagedObjectContext) { self.context = context }

    /// Stores raw bytes and returns the new asset id.
    func save(_ data: Data) throws -> UUID {
        let record = AssetRecord(context: context)
        record.id = UUID()
        record.data = data
        try context.save()
        return record.id!
    }

    func data(for id: UUID) -> Data? {
        let request = AssetRecord.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        request.fetchLimit = 1
        return (try? context.fetch(request))?.first?.data
    }

    func image(for id: UUID) -> PlatformImage? {
        if let hit = cache.object(forKey: id as NSUUID) { return hit }
        guard let data = data(for: id), let image = PlatformImage(data: data) else { return nil }
        cache.setObject(image, forKey: id as NSUUID)
        return image
    }

    // MARK: SVG

    /// True if the data parses as an SVG document.
    nonisolated static func isSVG(_ data: Data) -> Bool {
        let head = String(decoding: data.prefix(4096), as: UTF8.self).lowercased()
        return head.contains("<svg") && SVG(data: data) != nil
    }

    func svg(for id: UUID) -> SVG? {
        if let hit = svgCache.object(forKey: id as NSUUID) { return hit.svg }
        guard let data = data(for: id), let svg = SVG(data: data) else { return nil }
        svgCache.setObject(SVGBox(svg), forKey: id as NSUUID)
        return svg
    }

    /// Rasterises an SVG at roughly `pixelWidth` pixels wide (rounded up to a power of two
    /// so repeated edits reuse the cache). Stays sharp at print size.
    func svgImage(for id: UUID, pixelWidth: CGFloat) -> PlatformImage? {
        let bucket = Self.bucket(pixelWidth)
        let key = "\(id.uuidString)@\(bucket)" as NSString
        if let hit = svgImageCache.object(forKey: key) { return hit }
        guard let svg = svg(for: id), svg.size.width > 0 else { return nil }
        let scaled = svg.scaled(CGFloat(bucket) / svg.size.width)
        #if canImport(UIKit)
        let image = scaled.rasterize(scale: 1)
        #else
        let image = scaled.rasterize()
        #endif
        svgImageCache.setObject(image, forKey: key)
        return image
    }

    nonisolated static func bucket(_ width: CGFloat) -> Int {
        var b = 64
        while CGFloat(b) < width && b < 4096 { b *= 2 }
        return b
    }
}
