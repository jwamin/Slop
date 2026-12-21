//
//  HomeView.swift
//  jossy.tools
//
//  Grid of tool cards plus a "Continue" strip for the latest unfinished list (SPEC §4).
//

import CoreData
import SwiftUI

struct HomeView: View {
    @AppStorage(SettingsKey.calmMode) private var calmMode = SettingsDefault.calmMode

    @FetchRequest private var recentLists: FetchedResults<TaskList>

    init() {
        let request = TaskList.fetchRequest()
        request.predicate = NSPredicate(format: "isArchived == NO")
        request.sortDescriptors = [NSSortDescriptor(keyPath: \TaskList.updatedAt, ascending: false)]
        request.fetchLimit = 20
        _recentLists = FetchRequest(fetchRequest: request, animation: .default)
    }

    private var continueList: TaskList? {
        recentLists.first { !$0.isFinished && !($0.items ?? []).isEmpty }
    }

    private let columns = [GridItem(.adaptive(minimum: 160), spacing: 16)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(TinkerCopy.homeGreeting.text(calm: calmMode))
                    .font(.title3)
                    .foregroundStyle(.secondary)

                if let list = continueList {
                    ContinueStrip(list: list, calmMode: calmMode)
                }

                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(ToolKind.allCases) { tool in
                        NavigationLink(value: AppRoute.tool(tool)) {
                            ToolCard(tool: tool)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding()
        }
        .background(Color.canvas)
        .navigationTitle("jossy.tools")
        .toolbar {
            #if os(iOS)
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink(value: AppRoute.history) {
                    Label("History", systemImage: "clock.arrow.circlepath")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: AppRoute.settings) {
                    Label("Settings", systemImage: "gearshape")
                }
            }
            #endif
        }
    }
}

struct ToolCard: View {
    let tool: ToolKind

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: tool.systemImage)
                    .font(.title2)
                    .foregroundStyle(tool.tint)
                    .accessibilityHidden(true)
                Spacer()
                if !tool.isMVP {
                    Text("Soon")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(.quaternary, in: Capsule())
                }
            }
            Text(tool.name)
                .font(.headline)
                .foregroundStyle(Color.ink)
            Text(tool.summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding()
        .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(tool.tint.opacity(0.35)))
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
        .accessibilityHint(tool.isMVP ? "" : "Coming soon")
    }
}

private struct ContinueStrip: View {
    @ObservedObject var list: TaskList
    let calmMode: Bool

    var body: some View {
        NavigationLink(value: AppRoute.taskList(list.objectID)) {
            HStack(spacing: 12) {
                Image(systemName: "arrow.uturn.forward.circle.fill")
                    .font(.title)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(TinkerCopy.continueHeading.text(calm: calmMode))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(list.title.isEmpty ? "Untitled list" : list.title)
                        .font(.headline)
                    if let next = list.nextStep {
                        Text("Next: \(next.text)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding()
            .background(.background, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        HomeView()
            .appRouteDestinations()
    }
    .environment(\.managedObjectContext, PersistenceController.preview.viewContext)
    .environment(PersistenceController.preview)
}
