//
//  TaskListDetailView.swift
//  jossy.tools
//
//  A saved TaskList. M0: tick off, add by hand, delete, reorder.
//  Nested sub-steps, editing and "break down further" arrive in M2.
//

import CoreData
import SwiftUI

struct TaskListDetailView: View {
    @ObservedObject var list: TaskList
    @Environment(PersistenceController.self) private var persistence

    @FetchRequest private var items: FetchedResults<TaskItem>
    @State private var newStep = ""

    init(list: TaskList) {
        self.list = list
        let request = TaskItem.fetchRequest()
        request.predicate = NSPredicate(format: "list == %@ AND parent == nil", list)
        request.sortDescriptors = [NSSortDescriptor(keyPath: \TaskItem.order, ascending: true)]
        _items = FetchRequest(fetchRequest: request, animation: .default)
    }

    var body: some View {
        List {
            Section {
                ForEach(items) { item in
                    TaskItemRow(item: item) {
                        item.setDone(!item.isDone)
                        persistence.save()
                    }
                }
                .onDelete(perform: delete)
                .onMove(perform: move)

                HStack {
                    TextField("Add a step", text: $newStep)
                        .onSubmit(addStep)
                    Button("Add", systemImage: "plus.circle.fill", action: addStep)
                        .labelStyle(.iconOnly)
                        .disabled(newStep.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            } header: {
                SpiceLevelLabel(level: Int(list.spiceLevel))
            }
        }
        .navigationTitle(list.title.isEmpty ? "Untitled list" : list.title)
        .toolbar {
            #if os(iOS)
            EditButton()
            #endif
        }
    }

    private func addStep() {
        let text = newStep.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let item = TaskItem(context: persistence.viewContext)
        item.text = text
        item.order = (items.last?.order ?? -1) + 1
        item.list = list
        list.updatedAt = .now
        if persistence.save() { newStep = "" }
    }

    private func delete(at offsets: IndexSet) {
        offsets.map { items[$0] }.forEach(persistence.viewContext.delete)
        list.updatedAt = .now
        persistence.save()
    }

    /// Fractional ordering: only the moved item is rewritten.
    private func move(from source: IndexSet, to destination: Int) {
        guard let index = source.first, source.count == 1 else { return }
        let moved = items[index]
        let remaining = items.enumerated().filter { $0.offset != index }.map(\.element)
        let target = destination > index ? destination - 1 : destination
        moved.order = FractionalOrder.between(
            target > 0 ? remaining[target - 1].order : nil,
            target < remaining.count ? remaining[target].order : nil
        )
        list.updatedAt = .now
        persistence.save()
    }
}

/// Order keys for cheap reordering (SPEC §7, TaskItem.order).
nonisolated enum FractionalOrder {
    static func between(_ before: Double?, _ after: Double?) -> Double {
        switch (before, after) {
        case let (before?, after?): (before + after) / 2
        case let (before?, nil): before + 1
        case let (nil, after?): after - 1
        case (nil, nil): 0
        }
    }
}

private struct TaskItemRow: View {
    @ObservedObject var item: TaskItem
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 12) {
                Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.isDone ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                Text(item.text)
                    .strikethrough(item.isDone)
                    .foregroundStyle(item.isDone ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.text)
        .accessibilityValue(item.isDone ? "Done" : "Not done")
        .accessibilityHint("Double-tap to toggle")
    }
}

#Preview {
    let context = PersistenceController.preview.viewContext
    let list = (try? context.fetch(TaskList.fetchRequest()))?.first ?? TaskList(context: context)
    return NavigationStack { TaskListDetailView(list: list) }
        .environment(\.managedObjectContext, context)
        .environment(PersistenceController.preview)
}
