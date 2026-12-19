//
//  WorkoutActivity.swift
//  fit
//
//  The Live Activity for a workout in progress. The app starts and updates it; the widget
//  extension draws it on the lock screen and in the Dynamic Island.
//

#if os(iOS)
import ActivityKit
import Foundation

// `nonisolated` throughout: ActivityKit encodes these off the main actor, and the app target
// would otherwise make them main-actor types. The state holds plain values only, for the same reason.
nonisolated struct WorkoutActivityAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable {
        var title: String
        var startedAt: Date
        /// The latest set. Rest is timed from here.
        var lastSetAt: Date
        var sets: Int
        /// Weight lifted so far, in the user's unit: "4.3 t".
        var volume: String
        /// `MuscleGroup` raw values, most trained first.
        var muscles: [String]
        /// The latest set: "Bench press" and "80 kg × 5".
        var lastExercise: String
        var lastSet: String
        /// Finished from the app. The activity shows a summary until it goes away.
        var isFinished: Bool
    }

    /// The workout this activity follows, so the next workout gets an activity of its own.
    var workoutID: String
}
#endif
