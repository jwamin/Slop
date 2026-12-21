//
//  AppRoute.swift
//  jossy.tools
//

import CoreData
import SwiftUI

/// Every place the app can navigate to, shared by the sidebar (iPad/Mac) and the stack (iPhone).
enum AppRoute: Hashable {
    case home
    case tool(ToolKind)
    case taskList(NSManagedObjectID)
    case history
    case settings
}

/// Resolves a route to its screen.
struct RouteDestination: View {
    let route: AppRoute
    @Environment(\.managedObjectContext) private var context

    var body: some View {
        switch route {
        case .home:
            HomeView()
        case .tool(let tool):
            ToolDestination(tool: tool)
        case .taskList(let id):
            if let list = try? context.existingObject(with: id) as? TaskList {
                TaskListDetailView(list: list)
            } else {
                ContentUnavailableView("List not found", systemImage: "questionmark.folder")
            }
        case .history:
            HistoryView()
        case .settings:
            SettingsView()
        }
    }
}

struct ToolDestination: View {
    let tool: ToolKind

    var body: some View {
        switch tool {
        case .breakdown: BreakdownView()
        case .toneRewriter: ToneRewriterView()
        case .toneReader: ToneReaderView()
        case .brainDump, .estimate, .explainer: ComingSoonView(tool: tool, milestone: "M6")
        }
    }
}

extension View {
    /// Registers `AppRoute` destinations on the enclosing `NavigationStack`.
    func appRouteDestinations() -> some View {
        navigationDestination(for: AppRoute.self) { RouteDestination(route: $0) }
    }
}
