//
//  ShirtyApp.swift
//  Shirty
//
//  Created by Jocelyn Manger on 12/15/26.
//

import SwiftUI
import CoreData

@main
struct ShirtyApp: App {
    let persistenceController = PersistenceController.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
    }
}
