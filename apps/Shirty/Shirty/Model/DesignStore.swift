import CoreData

extension DesignRecord {
    /// Decoded design; empty `Design` if nothing stored or data is corrupt.
    var design: Design {
        get {
            guard let designJSON, let d = try? JSONDecoder().decode(Design.self, from: designJSON) else {
                return Design(name: name ?? "Untitled")
            }
            return d
        }
        set {
            designJSON = try? JSONEncoder().encode(newValue)
            name = newValue.name
            updatedAt = Date()
        }
    }

    @discardableResult
    static func create(in context: NSManagedObjectContext, design: Design = Design()) -> DesignRecord {
        let record = DesignRecord(context: context)
        record.id = UUID()
        record.design = design
        return record
    }

    func duplicate() -> DesignRecord {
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
