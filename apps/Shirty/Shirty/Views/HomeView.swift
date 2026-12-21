import SwiftUI
import CoreData

/// Grid of saved designs. Projects and tags are optional ways to filter the grid.
struct HomeView: View {
    private enum Filter: Hashable {
        case all, unfiled
        case project(NSManagedObjectID)
        case tag(String)
    }

    @Environment(\.managedObjectContext) private var context

    @FetchRequest(sortDescriptors: [NSSortDescriptor(keyPath: \DesignRecord.updatedAt, ascending: false)])
    private var records: FetchedResults<DesignRecord>

    @FetchRequest(sortDescriptors: [NSSortDescriptor(keyPath: \ProjectRecord.createdAt, ascending: true)])
    private var projects: FetchedResults<ProjectRecord>

    @State private var filter: Filter = .all
    @State private var newProjectName = ""
    @State private var showingNewProject = false
    @State private var tagEditing: DesignRecord?
    @State private var tagText = ""

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 16)]

    private var allTags: [String] {
        Set(records.flatMap { $0.design.tags }).sorted()
    }

    private var visible: [DesignRecord] {
        records.filter { record in
            switch filter {
            case .all: true
            case .unfiled: record.project == nil
            case .project(let id): record.project?.objectID == id
            case .tag(let tag): record.design.tags.contains(tag)
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if visible.isEmpty {
                    ContentUnavailableView("No designs here", systemImage: "tshirt",
                                           description: Text("Tap + to start a new design."))
                        .padding(.top, 80)
                }
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(visible) { record in
                        NavigationLink(value: record) { card(for: record) }
                            .buttonStyle(.plain)
                    }
                }
                .padding()
            }
            .navigationTitle(title)
            .navigationDestination(for: DesignRecord.self) { EditorView(record: $0) }
            .toolbar {
                ToolbarItem { filterMenu }
                ToolbarItem {
                    Button("New Design", systemImage: "plus", action: newDesign)
                }
            }
            .alert("New Project", isPresented: $showingNewProject) {
                TextField("Name (e.g. Summer Capsule)", text: $newProjectName)
                Button("Create") {
                    let name = newProjectName.trimmingCharacters(in: .whitespaces)
                    if !name.isEmpty { ProjectRecord.create(in: context, name: name); save() }
                }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Tags", isPresented: Binding(get: { tagEditing != nil }, set: { if !$0 { tagEditing = nil } })) {
                TextField("Comma-separated", text: $tagText)
                Button("Save") { applyTags() }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private var title: String {
        switch filter {
        case .all: "Shirty"
        case .unfiled: "No Project"
        case .project(let id): projects.first { $0.objectID == id }?.displayName ?? "Project"
        case .tag(let t): "#\(t)"
        }
    }

    private var filterMenu: some View {
        Menu("Filter", systemImage: "line.3.horizontal.decrease.circle") {
            Picker("Show", selection: $filter) {
                Text("All Designs").tag(Filter.all)
                Text("No Project").tag(Filter.unfiled)
                ForEach(projects) { Text($0.displayName).tag(Filter.project($0.objectID)) }
                ForEach(allTags, id: \.self) { Text("#\($0)").tag(Filter.tag($0)) }
            }
            Divider()
            Button("New Project…", systemImage: "folder.badge.plus") {
                newProjectName = ""
                showingNewProject = true
            }
            if case .project(let id) = filter, let p = projects.first(where: { $0.objectID == id }) {
                Button("Delete This Project", systemImage: "trash", role: .destructive) {
                    context.delete(p)   // designs are kept; they just become unfiled
                    filter = .all
                    save()
                }
            }
        }
    }

    private func card(for record: DesignRecord) -> some View {
        let design = record.design
        return VStack(spacing: 6) {
            ShirtMockupView(design: design)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 12).fill(.quaternary.opacity(0.4)))
            Text(design.name).font(.headline).lineLimit(1)
            if let project = record.project {
                Text(project.displayName).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .contextMenu {
            Menu("Move to Project", systemImage: "folder") {
                Button("None") { record.project = nil; save() }
                ForEach(projects) { p in
                    Button(p.displayName) { record.project = p; save() }
                }
            }
            Button("Edit Tags…", systemImage: "tag") {
                tagText = design.tags.joined(separator: ", ")
                tagEditing = record
            }
            Button("Duplicate", systemImage: "plus.square.on.square") {
                let copy = record.duplicate()
                copy.project = record.project
                save()
            }
            Button("Delete", systemImage: "trash", role: .destructive) {
                context.delete(record)
                save()
            }
        }
    }

    private func applyTags() {
        guard let record = tagEditing else { return }
        var d = record.design
        d.tags = tagText.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { !$0.isEmpty }
        record.design = d
        save()
        tagEditing = nil
    }

    private func newDesign() {
        let record = DesignRecord.create(in: context)
        if case .project(let id) = filter { record.project = projects.first { $0.objectID == id } }
        save()
    }

    private func save() {
        do { try context.save() } catch { assertionFailure("Save failed: \(error)") }
    }
}

extension Color {
    init(_ c: RGBAColor) {
        self.init(.sRGB, red: c.red, green: c.green, blue: c.blue, opacity: c.alpha)
    }
}

#Preview {
    HomeView().environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
}
