import CoreData

/// Local Core Data stack. CloudKit sync is intentionally off for v1.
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

    let container: NSPersistentContainer

    init(inMemory: Bool = false) {
        container = NSPersistentContainer(name: "Shirty")
        if inMemory {
            container.persistentStoreDescriptions.first!.url = URL(fileURLWithPath: "/dev/null")
        }
        container.loadPersistentStores { _, error in
            if let error { fatalError("Failed to load store: \(error)") }
        }
        container.viewContext.automaticallyMergesChangesFromParent = true
    }
}
