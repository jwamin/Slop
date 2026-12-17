import CoreData

enum DesignLoadResult: Equatable {
    case design(Design)
    case empty
    case undecodable
}

extension DesignRecord {
    /// Decoded design; an empty `Design` if nothing is stored or the data cannot be read.
    /// Writing is ignored while the stored JSON is undecodable (see `loadDesign()`); use
    /// `resetDesign(to:)` to deliberately replace it.
    var design: Design {
        get {
            if case .design(let d) = loadDesign() { return d }
            return Design(name: name ?? "Untitled")
        }
        set { _ = save(design: newValue) }
    }

    /// Distinguishes "nothing stored yet" from "stored but unreadable".
    func loadDesign() -> DesignLoadResult {
        guard let designJSON, !designJSON.isEmpty else { return .empty }
        guard let d = try? JSONDecoder().decode(Design.self, from: designJSON) else { return .undecodable }
        return .design(d)
    }

    var isDesignUndecodable: Bool { loadDesign() == .undecodable }

    /// Stores `design`. Refuses (returns false, touching nothing) if existing JSON is undecodable.
    @discardableResult
    func save(design newValue: Design) -> Bool {
        guard !isDesignUndecodable else { return false }
        write(newValue)
        return true
    }

    /// Explicitly discards unreadable stored data and stores `design` instead.
    func resetDesign(to newValue: Design = Design()) { write(newValue) }

    private func write(_ newValue: Design) {
        designJSON = try? JSONEncoder().encode(newValue)
        name = newValue.name
        updatedAt = Date()
    }

    @discardableResult
    static func create(in context: NSManagedObjectContext, design: Design = Design()) -> DesignRecord {
        let record = DesignRecord(context: context)
        record.id = UUID()
        record.design = design
        return record
    }

    func duplicate() -> DesignRecord {
        if loadDesign() == .undecodable {
            // Keep the raw bytes so nothing is lost; the copy is equally unreadable and protected.
            let copy = DesignRecord(context: managedObjectContext!)
            copy.id = UUID()
            copy.designJSON = designJSON
            copy.name = (name ?? "Untitled") + " Copy"
            copy.updatedAt = Date()
            return copy
        }
        var copy = design
        copy.name += " Copy"
        return DesignRecord.create(in: managedObjectContext!, design: copy)
    }
}

extension ProjectRecord {
    /// A project (capsule / brand / collection). Purely an optional grouping for display.
    @discardableResult
    static func create(in context: NSManagedObjectContext, name: String) -> ProjectRecord {
        let project = ProjectRecord(context: context)
        project.id = UUID()
        project.name = name
        project.createdAt = Date()
        return project
    }

    var displayName: String { name ?? "Untitled Project" }
}
