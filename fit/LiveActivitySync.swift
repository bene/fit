//
//  LiveActivitySync.swift
//  fit
//
//  Keeps the workout in progress on the lock screen and in the Dynamic Island.
//

#if os(iOS)
import ActivityKit
import SwiftData
import SwiftUI

/// What the Live Activity should show: the workout in progress, or the one just finished.
struct LiveWorkout: Equatable {
    let workoutID: String
    let state: WorkoutActivityAttributes.ContentState
    /// When the next set would start a new workout. The activity goes stale then.
    let expiresAt: Date

    /// The workout in progress at `now`, else the latest one finished that could still be resumed.
    /// `workouts` must be newest first.
    init?(workouts: [Workout], unit: WeightUnit, gap: TimeInterval, now: Date) {
        // Only workouts whose last set is within the gap can be running or resumable.
        let recent = workouts.prefix(while: { now.timeIntervalSince($0.endedAt) <= gap })
        let running = recent.first { WorkoutGrouping.isActive($0, at: now, gap: gap) }
        guard let workout = running ?? recent.first(where: { $0.isFinished && !$0.sortedSets.isEmpty }) else { return nil }

        let last = workout.sortedSets.last
        workoutID = Self.id(of: workout)
        expiresAt = workout.endedAt.addingTimeInterval(gap)
        state = WorkoutActivityAttributes.ContentState(
            title: workout.title,
            startedAt: workout.startedAt,
            lastSetAt: workout.endedAt,
            sets: workout.sortedSets.count,
            volume: Fmt.volume(workout.totalVolumeKg, unit),
            muscles: workout.muscleBreakdown.prefix(6).map(\.group.rawValue),
            lastExercise: last?.exercise?.name ?? "",
            lastSet: last.map { Fmt.set($0, unit) } ?? "",
            isFinished: workout.isFinished
        )
    }

    /// Stable across launches, so an activity still finds its workout after the app was closed.
    private static func id(of workout: Workout) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = (try? encoder.encode(workout.persistentModelID)) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }
}

enum LiveActivitySync {
    /// How long a finished workout's summary stays on the lock screen.
    static let summaryDuration: TimeInterval = 15 * 60

    private static var pending: Task<Void, Never>?

    /// Starts, updates or ends the Live Activity to match `live`. Calls run one after another,
    /// so two quick changes can't both start an activity.
    static func show(_ live: LiveWorkout?) async {
        let previous = pending
        let task = Task {
            await previous?.value
            await apply(live)
        }
        pending = task
        await task.value
    }

    private static func apply(_ live: LiveWorkout?) async {
        // Same rule as the widgets: the `-demo` store never reaches a phone's lock screen.
        guard WidgetSync.isEnabled else { return }
        let activities = Activity<WorkoutActivityAttributes>.activities

        // Any other workout is over: it ran out, was deleted, or a new one began.
        for activity in activities where activity.attributes.workoutID != live?.workoutID {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        guard let live else { return }

        let own = activities.filter { $0.attributes.workoutID == live.workoutID }
        let current = own.first { $0.activityState == .active || $0.activityState == .stale }

        if live.state.isFinished {
            // Finished from the app: end with a summary. Never start an activity for a finished workout.
            await current?.end(ActivityContent(state: live.state, staleDate: nil),
                               dismissalPolicy: .after(.now.addingTimeInterval(summaryDuration)))
            return
        }

        let content = ActivityContent(state: live.state, staleDate: live.expiresAt)
        if let current {
            await current.update(content)
            return
        }
        // Cleared from the lock screen while running: leave it cleared for the rest of this workout.
        if own.contains(where: { $0.activityState == .dismissed && !$0.content.state.isFinished }) { return }
        // Resumed after finishing: the summary makes way for a running activity.
        for activity in own {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        do {
            _ = try Activity.request(attributes: WorkoutActivityAttributes(workoutID: live.workoutID),
                                     content: content, pushType: nil)
        } catch {
            // Too many activities, or the app is in the background: try again with the next change.
        }
    }
}

extension View {
    /// Shows the workout in progress as a Live Activity and keeps it in step with every set,
    /// whichever screen (or device, through iCloud) the change came from.
    func workoutLiveActivity() -> some View {
        modifier(WorkoutLiveActivity())
    }
}

private struct WorkoutLiveActivity: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Workout.endedAt, order: .reverse) private var workouts: [Workout]
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .kg
    @AppStorage(SettingsKey.groupingGapHours) private var gapHours: Double = 3
    /// Moved on when the workout runs out and when the app comes back, so time passing counts as a change.
    @State private var now = Date.now

    func body(content: Content) -> some View {
        let live = liveWorkout(at: now)
        content
            .task(id: live) {
                await LiveActivitySync.show(live)
                // Still open when the next set would start a new workout: end this one then.
                guard let live else { return }
                try? await Task.sleep(for: .seconds(max(0, live.expiresAt.timeIntervalSinceNow) + 1))
                if !Task.isCancelled { now = .now }
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                now = .now
                // Even if nothing changed here: Live Activities may have been switched on in Settings meanwhile.
                Task { await LiveActivitySync.show(liveWorkout(at: .now)) }
            }
    }

    private func liveWorkout(at date: Date) -> LiveWorkout? {
        LiveWorkout(workouts: workouts, unit: unit, gap: gapHours * 3600, now: date)
    }
}
#endif
