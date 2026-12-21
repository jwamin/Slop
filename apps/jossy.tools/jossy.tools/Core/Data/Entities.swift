//
//  Entities.swift
//  jossy.tools
//
//  Hand-written NSManagedObject subclasses for the Core Data model
//  (codegen is set to Manual/None in jossy_tools.xcdatamodeld).
//
//  CloudKit rules (SPEC §7): every attribute is optional or has a default,
//  no unique constraints, every relationship is optional and has an inverse,
//  and no ordered relationships, so TaskItem ordering uses the `order` field.
//

import CoreData
import Foundation

// MARK: - TaskList

@objc(TaskList)
nonisolated final class TaskList: NSManagedObject, Identifiable {
    @NSManaged var id: UUID?
    @NSManaged var title: String
    @NSManaged var createdAt: Date?
    @NSManaged var updatedAt: Date?
    @NSManaged var spiceLevel: Int16
    @NSManaged var isArchived: Bool
    @NSManaged var items: Set<TaskItem>?

    @nonobjc static func fetchRequest() -> NSFetchRequest<TaskList> {
        NSFetchRequest<TaskList>(entityName: "TaskList")
    }

    override func awakeFromInsert() {
        super.awakeFromInsert()
        let now = Date.now
        setPrimitiveValue(UUID(), forKey: "id")
        setPrimitiveValue(now, forKey: #keyPath(TaskList.createdAt))
        setPrimitiveValue(now, forKey: #keyPath(TaskList.updatedAt))
    }

    /// Top-level items (no parent), in display order.
    var rootItems: [TaskItem] {
        (items ?? []).filter { $0.parent == nil }.sorted { $0.order < $1.order }
    }

    /// The first undone top-level step, for the "Continue" strip and later the Next Step widget.
    var nextStep: TaskItem? {
        rootItems.first { !$0.isDone }
    }

    var isFinished: Bool {
        let roots = rootItems
        return !roots.isEmpty && roots.allSatisfy(\.isDone)
    }
}

// MARK: - TaskItem

@objc(TaskItem)
nonisolated final class TaskItem: NSManagedObject, Identifiable {
    @NSManaged var id: UUID?
    @NSManaged var text: String
    /// Fractional ordering, so a reorder only rewrites the moved item.
    @NSManaged var order: Double
    @NSManaged var isDone: Bool
    @NSManaged var doneAt: Date?
    @NSManaged @objc(estimateMinLow) private var estimateMinLowValue: NSNumber?
    @NSManaged @objc(estimateMinHigh) private var estimateMinHighValue: NSNumber?
    @NSManaged var list: TaskList?
    @NSManaged var parent: TaskItem?
    @NSManaged var children: Set<TaskItem>?

    @nonobjc static func fetchRequest() -> NSFetchRequest<TaskItem> {
        NSFetchRequest<TaskItem>(entityName: "TaskItem")
    }

    override func awakeFromInsert() {
        super.awakeFromInsert()
        setPrimitiveValue(UUID(), forKey: "id")
    }

    var sortedChildren: [TaskItem] {
        (children ?? []).sorted { $0.order < $1.order }
    }

    var estimateMinLow: Int? {
        get { estimateMinLowValue?.intValue }
        set { estimateMinLowValue = newValue.map { NSNumber(value: $0) } }
    }

    var estimateMinHigh: Int? {
        get { estimateMinHighValue?.intValue }
        set { estimateMinHighValue = newValue.map { NSNumber(value: $0) } }
    }

    func setDone(_ done: Bool) {
        isDone = done
        doneAt = done ? .now : nil
        list?.updatedAt = .now
    }
}

// MARK: - HistoryEntry

@objc(HistoryEntry)
nonisolated final class HistoryEntry: NSManagedObject, Identifiable {
    @NSManaged var id: UUID?
    /// `ToolKind` raw value.
    @NSManaged var tool: String
    @NSManaged var input: String
    /// The encoded structured output of the run.
    @NSManaged var outputJSON: Data?
    /// `EngineKind` raw value: "onDevice" or "claude".
    @NSManaged var engine: String
    @NSManaged var createdAt: Date?
    @NSManaged var isPinned: Bool

    @nonobjc static func fetchRequest() -> NSFetchRequest<HistoryEntry> {
        NSFetchRequest<HistoryEntry>(entityName: "HistoryEntry")
    }

    override func awakeFromInsert() {
        super.awakeFromInsert()
        setPrimitiveValue(UUID(), forKey: "id")
        setPrimitiveValue(Date.now, forKey: #keyPath(HistoryEntry.createdAt))
    }

    var toolKind: ToolKind? { ToolKind(rawValue: tool) }
}
