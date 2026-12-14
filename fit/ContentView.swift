//
//  ContentView.swift
//  fit
//
//  Created by Bene on 14.12.26.
//

import SwiftUI
import SwiftData

enum AppTab: Hashable {
    case today, progress, exercises, history
}

enum Route: Hashable {
    case log(Exercise, ExerciseVariant?)
    case exercise(Exercise, ExerciseVariant? = nil)
    case workout(Workout)
}

struct ContentView: View {
    @State private var tab: AppTab = DebugLaunch.initialTab

    var body: some View {
        TabView(selection: $tab) {
            Tab("Today", systemImage: "figure.strengthtraining.traditional", value: AppTab.today) {
                TodayView()
            }
            Tab("Progress", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.progress) {
                ProgressScreen()
            }
            Tab("Exercises", systemImage: "dumbbell.fill", value: AppTab.exercises) {
                ExerciseLibraryView()
            }
            Tab("History", systemImage: "calendar", value: AppTab.history) {
                HistoryView()
            }
        }
        .tint(Theme.tint)
    }
}

extension View {
    /// Shared navigation destinations for every tab's stack.
    func appRoutes() -> some View {
        navigationDestination(for: Route.self) { route in
            Group {
                switch route {
                case let .log(exercise, variant):
                    LogSetView(exercise: exercise, variant: variant)
                case let .exercise(exercise, variant):
                    ExerciseDetailView(exercise: exercise, variant: variant)
                case let .workout(workout):
                    WorkoutDetailView(workout: workout)
                }
            }
            #if os(iOS)
            .toolbar(.hidden, for: .tabBar)
            #endif
        }
    }
}

/// Debug-only launch arguments for jumping straight to a screen (`-screen log`).
enum DebugLaunch {
    static var screen: String? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "-screen"), index + 1 < args.count { return args[index + 1] }
        #endif
        return nil
    }

    static var initialTab: AppTab {
        switch screen {
        case "library", "detail", "editor": .exercises
        case "history", "workout": .history
        case "progress": .progress
        default: .today
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(DemoData.previewContainer)
}
