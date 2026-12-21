//
//  RootView.swift
//  jossy.tools
//
//  iPhone: a NavigationStack rooted at the Home grid.
//  iPad and Mac: a NavigationSplitView with tools, task lists and History in the sidebar.
//

import CoreData
import SwiftUI

struct RootView: View {
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    var body: some View {
        #if os(iOS)
        if sizeClass == .compact {
            CompactRootView()
        } else {
            SplitRootView()
        }
        #else
        SplitRootView()
        #endif
    }
}

// MARK: - iPhone

private struct CompactRootView: View {
    @State private var path: [AppRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            HomeView()
                .appRouteDestinations()
        }
    }
}

// MARK: - iPad and Mac

private struct SplitRootView: View {
    @State private var selection: AppRoute? = .home

    var body: some View {
        NavigationSplitView {
            Sidebar(selection: $selection)
        } detail: {
            NavigationStack {
                RouteDestination(route: selection ?? .home)
                    .appRouteDestinations()
            }
            .id(selection)
        }
    }
}

private struct Sidebar: View {
    @Binding var selection: AppRoute?

    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \TaskList.updatedAt, ascending: false)],
        predicate: NSPredicate(format: "isArchived == NO"),
        animation: .default
    )
    private var lists: FetchedResults<TaskList>

    var body: some View {
        List(selection: $selection) {
            Label("Home", systemImage: "square.grid.2x2")
                .tag(AppRoute.home)

            Section("Tools") {
                ForEach(ToolKind.allCases) { tool in
                    Label(tool.name, systemImage: tool.systemImage)
                        .tag(AppRoute.tool(tool))
                }
            }

            Section("Lists") {
                if lists.isEmpty {
                    Text("No lists yet")
                        .foregroundStyle(.secondary)
                }
                ForEach(lists) { list in
                    Label(list.title.isEmpty ? "Untitled list" : list.title, systemImage: "checklist")
                        .tag(AppRoute.taskList(list.objectID))
                }
            }

            Section {
                Label("History", systemImage: "clock.arrow.circlepath")
                    .tag(AppRoute.history)
                #if os(iOS)
                Label("Settings", systemImage: "gearshape")
                    .tag(AppRoute.settings)
                #endif
            }
        }
        .navigationTitle("jossy.tools")
        #if os(macOS)
        .navigationSplitViewColumnWidth(min: 200, ideal: 230)
        #endif
    }
}

#Preview {
    RootView()
        .environment(\.managedObjectContext, PersistenceController.preview.viewContext)
        .environment(PersistenceController.preview)
}
