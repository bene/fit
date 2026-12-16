//
//  WidgetSync.swift
//  fit
//
//  Hands the training history to the home screen widgets.
//

import Foundation
import SwiftData
import WidgetKit

enum WidgetSync {
    /// The `-demo` store is fake: it only reaches the widgets in the simulator, never on a phone.
    static var isEnabled: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        !fitApp.isDemo
        #endif
    }

    /// Saves the history for the widgets and asks them to redraw, if anything changed.
    static func update(from context: ModelContext) {
        #if os(iOS)
        guard isEnabled, let url = ProgressSnapshot.fileURL else { return }
        let workouts = (try? context.fetch(FetchDescriptor<Workout>())) ?? []
        let unit = UserDefaults.standard.string(forKey: SettingsKey.unit).flatMap(WeightUnit.init(rawValue:)) ?? .kg
        let snapshot = ProgressSnapshot(unit: unit, log: TrainingLog.build(from: workouts).log)
        guard let data = try? snapshot.encoded() else { return }
        // Unchanged since the last save: leave the widgets' refresh budget alone.
        if (try? Data(contentsOf: url)) == data { return }
        do {
            try data.write(to: url, options: .atomic)
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            // The widgets keep showing the last saved history.
        }
        #endif
    }
}
