//
//  JossyToolsApp.swift
//  jossy.tools
//

import SwiftUI

@main
struct JossyToolsApp: App {
    private let persistence = PersistenceController.shared
    @AppStorage(SettingsKey.historyRetentionDays) private var retentionDays = SettingsDefault.historyRetentionDays
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.managedObjectContext, persistence.viewContext)
                .environment(persistence)
                .tint(.accent)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: persistence.trimHistory(olderThan: retentionDays)
            case .background: persistence.save()
            default: break
            }
        }

        #if os(macOS)
        Settings {
            NavigationStack {
                SettingsView()
            }
            .frame(minWidth: 480, minHeight: 560)
            .environment(\.managedObjectContext, persistence.viewContext)
            .environment(persistence)
        }
        #endif
    }
}
