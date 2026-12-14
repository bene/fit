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
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Exercise.self,
            ExerciseVariant.self,
            SetEntry.self,
            Workout.self,
        ])
        #if DEBUG
        // Launch with `-demo` to explore the app with sample data in a throwaway store.
        let demo = ProcessInfo.processInfo.arguments.contains("-demo")
        #else
        let demo = false
        #endif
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
    }
}
