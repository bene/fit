//
//  fitApp.swift
//  fit
//
//  Created by Bene on 14.12.26.
//

import SwiftUI
import SwiftData

@main
struct fitApp: App {
    /// Launched with `-demo`: sample data in a throwaway store.
    static var isDemo: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-demo")
        #else
        false
        #endif
    }

    @Environment(\.scenePhase) private var scenePhase

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Exercise.self,
            ExerciseVariant.self,
            SetEntry.self,
            Workout.self,
        ])
        // Launch with `-demo` to explore the app with sample data in a throwaway store.
        let demo = isDemo
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: demo)

        do {
            let container = try ModelContainer(for: schema, configurations: [modelConfiguration])
            #if DEBUG
            if demo { DemoData.seed(into: container.mainContext) }
            #endif
            return container
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(sharedModelContainer)
        .onChange(of: scenePhase) { _, phase in
            // Leaving the app: hand the latest history to the widgets.
            if phase == .background {
                WidgetSync.update(from: sharedModelContainer.mainContext)
            }
        }
    }
}
