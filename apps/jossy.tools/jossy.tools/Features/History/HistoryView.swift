//
//  HistoryView.swift
//  jossy.tools
//
//  Every run of every tool: searchable, swipe to delete or pin (SPEC §4).
//

import CoreData
import SwiftUI

struct HistoryView: View {
    @Environment(PersistenceController.self) private var persistence
    @AppStorage(SettingsKey.calmMode) private var calmMode = SettingsDefault.calmMode

    @FetchRequest(
        sortDescriptors: [
            NSSortDescriptor(keyPath: \HistoryEntry.isPinned, ascending: false),
            NSSortDescriptor(keyPath: \HistoryEntry.createdAt, ascending: false),
        ],
        animation: .default
    )
    private var entries: FetchedResults<HistoryEntry>

    @State private var search = ""

    var body: some View {
        List {
            ForEach(entries) { entry in
                HistoryRow(entry: entry)
                    .swipeActions(edge: .leading) {
                        Button {
                            entry.isPinned.toggle()
                            persistence.save()
                        } label: {
                            Label(entry.isPinned ? "Unpin" : "Pin", systemImage: entry.isPinned ? "pin.slash" : "pin")
                        }
                        .tint(.orange)
                    }
            }
            .onDelete(perform: delete)
        }
        .overlay {
            if entries.isEmpty {
                if search.isEmpty {
                    ContentUnavailableView(TinkerCopy.historyEmpty.text(calm: calmMode), systemImage: "tray")
                } else {
                    ContentUnavailableView.search(text: search)
                }
            }
        }
        .searchable(text: $search)
        .onChange(of: search) { _, text in
            entries.nsPredicate = text.isEmpty ? nil : NSPredicate(format: "input CONTAINS[cd] %@", text)
        }
        .navigationTitle("History")
    }

    private func delete(at offsets: IndexSet) {
        offsets.map { entries[$0] }.forEach(persistence.viewContext.delete)
        persistence.save()
    }
}

private struct HistoryRow: View {
    @ObservedObject var entry: HistoryEntry

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: entry.toolKind?.systemImage ?? "questionmark")
                .foregroundStyle(entry.toolKind?.tint ?? .secondary)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(entry.toolKind?.name ?? entry.tool)
                        .font(.headline)
                    if entry.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .accessibilityLabel("Pinned")
                    }
                    Spacer()
                    if let engine = EngineKind(rawValue: entry.engine) {
                        Text(engine.label)
                            .font(.caption)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.quaternary, in: Capsule())
                    }
                }
                Text(entry.input)
                    .lineLimit(2)
                    .foregroundStyle(.secondary)
                if let date = entry.createdAt {
                    Text(date, format: .relative(presentation: .named))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        HistoryView()
    }
    .environment(\.managedObjectContext, PersistenceController.preview.viewContext)
    .environment(PersistenceController.preview)
}
