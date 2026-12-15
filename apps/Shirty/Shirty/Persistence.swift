import CoreData

/// Core Data stack mirrored through CloudKit, so designs, projects and imported
/// assets persist and sync across the user's devices (iPhone, iPad, Mac).
struct PersistenceController {
    static let shared = PersistenceController()

    @MainActor
    static let preview: PersistenceController = {
        let result = PersistenceController(inMemory: true)
        let context = result.container.viewContext
        for (i, color) in [RGBAColor.white, .black, RGBAColor(red: 0.8, green: 0.1, blue: 0.1)].enumerated() {
            DesignRecord.create(in: context, design: Design(name: "Sample \(i + 1)", shirtColor: color))
        }
        try? context.save()
        return result
    }()

    let container: NSPersistentCloudKitContainer

    /// `inMemory` stores (previews, tests) are local only: no CloudKit mirroring.
    init(inMemory: Bool = false) {
        container = NSPersistentCloudKitContainer(name: "Shirty")
        let description = container.persistentStoreDescriptions.first!
        if inMemory {
            description.url = URL(fileURLWithPath: "/dev/null")
            description.cloudKitContainerOptions = nil
        }
        // Required for CloudKit mirroring.
        description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
        description.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)

        container.loadPersistentStores { _, error in
            if let error { fatalError("Failed to load store: \(error)") }
        }
        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
    }
}
