import CoreData
import SwiftUI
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
}
