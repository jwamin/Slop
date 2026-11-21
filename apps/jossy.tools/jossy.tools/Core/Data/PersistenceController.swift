//
//  PersistenceController.swift
//  jossy.tools
//
//  Core Data stack backed by NSPersistentCloudKitContainer (private database).
//

import CoreData
import Observation
import OSLog

@Observable
final class PersistenceController {
    static let shared = PersistenceController()

    /// In-memory store with sample data, for SwiftUI previews.
    static let preview: PersistenceController = {
        let controller = PersistenceController(inMemory: true)
        SampleData.insert(into: controller.container.viewContext)
        return controller
    }()

    @ObservationIgnored let container: NSPersistentCloudKitContainer
    private(set) var loadError: Error?

    /// Loaded once: several containers (app, previews, tests) must share one model,
    /// or Core Data can't tell which entity owns TaskList/TaskItem/HistoryEntry.
    static let model: NSManagedObjectModel = {
        guard let url = Bundle.main.url(forResource: "jossy_tools", withExtension: "momd"),
              let model = NSManagedObjectModel(contentsOf: url) else {
            preconditionFailure("Missing Core Data model jossy_tools.momd")
        }
        return model
    }()

    private static let logger = Logger(subsystem: "com.jossy.jossy-tools", category: "Persistence")

    var viewContext: NSManagedObjectContext { container.viewContext }

    /// - Parameter inMemory: Use a throwaway store with CloudKit sync off (previews and tests).
    init(inMemory: Bool = false) {
        container = NSPersistentCloudKitContainer(name: "jossy_tools", managedObjectModel: Self.model)

        guard let description = container.persistentStoreDescriptions.first else {
            preconditionFailure("The container has no persistent store description")
        }

        if inMemory {
            description.url = URL(fileURLWithPath: "/dev/null")
            description.cloudKitContainerOptions = nil
        }

        // Needed so CloudKit imports and other processes (share extension,
        // widgets) can be merged into the view context.
        description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
        description.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)

        var loadError: Error?
        container.loadPersistentStores { _, error in
            loadError = error
        }
        self.loadError = loadError
        if let loadError {
            Self.logger.error("Failed to load persistent store: \(loadError.localizedDescription, privacy: .public)")
            assertionFailure("Failed to load persistent store: \(loadError)")
        }

        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergePolicy.mergeByPropertyObjectTrump
        container.viewContext.name = "viewContext"
    }

    /// Saves the view context if it has changes. Logs failures instead of crashing.
    @discardableResult
    func save() -> Bool {
        let context = container.viewContext
        guard context.hasChanges else { return true }
        do {
            try context.save()
            return true
        } catch {
            Self.logger.error("Save failed: \(error.localizedDescription, privacy: .public)")
            context.rollback()
            return false
        }
    }

    /// Deletes every HistoryEntry, pinned or not (Settings → Clear all).
    func deleteAllHistory() {
        let context = container.viewContext
        let request = HistoryEntry.fetchRequest()
        if let entries = try? context.fetch(request) {
            entries.forEach(context.delete)
        }
        save()
    }

    /// Removes unpinned history older than `days` (SPEC §7, default 90).
    func trimHistory(olderThan days: Int, now: Date = .now) {
        guard days > 0,
              let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: now) else { return }
        let context = container.viewContext
        let request = HistoryEntry.fetchRequest()
        request.predicate = NSPredicate(format: "isPinned == NO AND createdAt < %@", cutoff as NSDate)
        if let entries = try? context.fetch(request) {
            entries.forEach(context.delete)
        }
        save()
    }
}

// MARK: - Sample data

enum SampleData {
    static func insert(into context: NSManagedObjectContext) {
        let list = TaskList(context: context)
        list.title = "Clean the kitchen"
        list.spiceLevel = 2
        for (index, text) in ["Clear the counters", "Load the dishwasher", "Wipe the surfaces", "Take out the bin"].enumerated() {
            let item = TaskItem(context: context)
            item.text = text
            item.order = Double(index)
            item.list = list
            if index == 0 { item.setDone(true) }
        }

        let rewrite = HistoryEntry(context: context)
        rewrite.tool = ToolKind.toneRewriter.rawValue
        rewrite.input = "can u send me the thing by friday"
        rewrite.engine = "onDevice"

        let reading = HistoryEntry(context: context)
        reading.tool = ToolKind.toneReader.rawValue
        reading.input = "Fine. Do whatever you think is best."
        reading.engine = "claude"
        reading.isPinned = true

        try? context.save()
    }
}
