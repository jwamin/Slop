//
//  BreakdownView.swift
//  jossy.tools
//
//  SPEC §5.1. M0: input + spice level, and "start a list by hand" so Core Data
//  and CloudKit sync can be exercised. AI generation arrives in M2.
//

import CoreData
import SwiftUI

struct BreakdownView: View {
    @Environment(PersistenceController.self) private var persistence
    @AppStorage(SettingsKey.defaultSpiceLevel) private var defaultSpice = SettingsDefault.defaultSpiceLevel

    @State private var task = ""
    @State private var spiceLevel: Int?
    @State private var createdList: TaskList?

    private var spice: Int { spiceLevel ?? defaultSpice }
    private var trimmedTask: String { task.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Form {
            Section("What needs doing?") {
                TextField("e.g. clean the kitchen", text: $task, axis: .vertical)
                    .lineLimit(1...4)
            }

            Section {
                Stepper(value: Binding(get: { spice }, set: { spiceLevel = $0 }), in: 1...5) {
                    LabeledContent("Spice level") {
                        SpiceLevelLabel(level: spice)
                    }
                }
            } footer: {
                Text(spice <= 2 ? "Just the gist." : spice >= 4 ? "Every tiny step." : "A sensible amount of detail.")
            }

            Section {
                Button {
                    // TODO(M2): run through EngineRouter.
                } label: {
                    Label("Break it down", systemImage: "wand.and.stars")
                }
                .disabled(true)

                Button("Start a list by hand", systemImage: "square.and.pencil", action: createList)
                    .disabled(trimmedTask.isEmpty)
            } footer: {
                Text("AI breakdowns arrive in M2.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle(ToolKind.breakdown.name)
        .navigationDestination(item: $createdList) { list in
            TaskListDetailView(list: list)
        }
    }

    private func createList() {
        let list = TaskList(context: persistence.viewContext)
        list.title = trimmedTask
        list.spiceLevel = Int16(spice)
        if persistence.save() {
            task = ""
            createdList = list
        }
    }
}

#Preview {
    NavigationStack { BreakdownView() }
        .environment(\.managedObjectContext, PersistenceController.preview.viewContext)
        .environment(PersistenceController.preview)
}
