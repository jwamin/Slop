//
//  DataModelTests.swift
//  jossy.toolsTests
//

import CoreData
import Foundation
import Testing
@testable import jossy_tools

@MainActor
struct DataModelTests {
    let persistence = PersistenceController(inMemory: true)
    var context: NSManagedObjectContext { persistence.viewContext }

    @Test func storeLoadsWithoutCloudKitInMemory() {
        #expect(persistence.loadError == nil)
        #expect(persistence.container.persistentStoreDescriptions.first?.cloudKitContainerOptions == nil)
    }

    @Test func taskListDefaults() throws {
        let list = TaskList(context: context)
        #expect(list.id != nil)
        #expect(list.createdAt != nil)
        #expect(list.title == "")
        #expect(list.spiceLevel == 3)
        #expect(list.isArchived == false)
        try context.save()
    }

    @Test func modelIsCloudKitCompatible() {
        let model = persistence.container.managedObjectModel
        for entity in model.entities {
            #expect(entity.uniquenessConstraints.isEmpty, "\(entity.name ?? "?") has unique constraints")
            for attribute in entity.attributesByName.values {
                #expect(attribute.isOptional || attribute.defaultValue != nil,
                        "\(entity.name ?? "?").\(attribute.name) needs optional or default")
            }
            for relationship in entity.relationshipsByName.values {
                #expect(relationship.isOptional, "\(entity.name ?? "?").\(relationship.name) must be optional")
                #expect(relationship.inverseRelationship != nil, "\(entity.name ?? "?").\(relationship.name) needs an inverse")
                #expect(!relationship.isOrdered, "\(entity.name ?? "?").\(relationship.name) must not be ordered")
            }
        }
    }

    @Test func deletingListCascadesToItemsAndChildren() throws {
        let list = TaskList(context: context)
        let step = TaskItem(context: context)
        step.list = list
        let subStep = TaskItem(context: context)
        subStep.parent = step
        subStep.list = list
        try context.save()

        context.delete(list)
        try context.save()

        #expect(try context.count(for: TaskItem.fetchRequest()) == 0)
    }

    @Test func rootItemsAndNextStep() throws {
        let list = TaskList(context: context)
        for (order, text) in [(2.0, "c"), (0.0, "a"), (1.0, "b")] {
            let item = TaskItem(context: context)
            item.text = text
            item.order = order
            item.list = list
        }
        let child = TaskItem(context: context)
        child.list = list
        child.parent = list.rootItems.first

        #expect(list.rootItems.map(\.text) == ["a", "b", "c"])
        list.rootItems[0].setDone(true)
        #expect(list.nextStep?.text == "b")
        #expect(list.rootItems[0].doneAt != nil)
        #expect(!list.isFinished)
        list.rootItems.forEach { $0.setDone(true) }
        #expect(list.isFinished)
    }

    @Test func optionalEstimatesRoundTrip() throws {
        let item = TaskItem(context: context)
        #expect(item.estimateMinLow == nil)
        item.estimateMinLow = 25
        item.estimateMinHigh = 40
        try context.save()
        #expect(item.value(forKey: "estimateMinLow") as? Int == 25)
        #expect(item.estimateMinHigh == 40)
        item.estimateMinLow = nil
        #expect(item.value(forKey: "estimateMinLow") == nil)
    }

    @Test func trimHistoryKeepsPinnedAndRecent() throws {
        let now = Date.now
        func entry(daysAgo: Int, pinned: Bool) {
            let e = HistoryEntry(context: context)
            e.createdAt = Calendar.current.date(byAdding: .day, value: -daysAgo, to: now)
            e.isPinned = pinned
            e.tool = ToolKind.breakdown.rawValue
        }
        entry(daysAgo: 200, pinned: false)
        entry(daysAgo: 200, pinned: true)
        entry(daysAgo: 10, pinned: false)
        try context.save()

        persistence.trimHistory(olderThan: 90, now: now)
        #expect(try context.count(for: HistoryEntry.fetchRequest()) == 2)

        persistence.trimHistory(olderThan: 0, now: now) // "Forever" keeps everything
        #expect(try context.count(for: HistoryEntry.fetchRequest()) == 2)

        persistence.deleteAllHistory()
        #expect(try context.count(for: HistoryEntry.fetchRequest()) == 0)
    }
}
