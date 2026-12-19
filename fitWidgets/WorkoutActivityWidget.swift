//
//  WorkoutActivityWidget.swift
//  fitWidgets
//
//  The workout in progress on the lock screen and in the Dynamic Island: what you're
//  training, how long you've rested since the last set, and the numbers so far.
//

import ActivityKit
import SwiftUI
import WidgetKit

struct WorkoutActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            WorkoutActivityView(state: context.state, isOver: context.isOver)
                .activityBackgroundTint(Theme.inkCard)
                .activitySystemActionForegroundColor(Theme.onInk)
                .widgetURL(DeepLink.today.url)
        } dynamicIsland: { context in
            let state = context.state, isOver = context.isOver
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.title)
                            .font(.stamp(.subheadline, .heavy))
                            .foregroundStyle(Theme.onInk)
                            .lineLimit(1)
                        Text(isOver ? "Finished" : state.since)
                            .font(.caption)
                            .foregroundStyle(Theme.onInk.opacity(0.6))
                            .lineLimit(1)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(isOver ? "Time" : "Rest")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Theme.onInk.opacity(0.6))
                        Group {
                            if isOver {
                                Text(state.duration)
                            } else {
                                RestClock(since: state.lastSetAt)
                            }
                        }
                        .font(.stamp(.title3, .heavy))
                        .foregroundStyle(isOver ? Theme.onInk : Theme.plateYellow)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 88, alignment: .trailing)
                    }
                    .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 10) {
                        PlateStripe(groups: state.muscleGroups, height: 5)
                        WorkoutActivityStats(state: state, isOver: isOver)
                    }
                    .padding(.horizontal, 4)
                    .environment(\.colorScheme, .dark)
                }
            } compactLeading: {
                Image(systemName: "figure.strengthtraining.traditional")
                    .foregroundStyle(Theme.plateYellow)
            } compactTrailing: {
                if isOver {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.plateYellow)
                } else {
                    RestClock(since: state.lastSetAt)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.plateYellow)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 42, alignment: .trailing)
                }
            } minimal: {
                Image(systemName: isOver ? "checkmark" : "figure.strengthtraining.traditional")
                    .foregroundStyle(Theme.plateYellow)
            }
            .widgetURL(DeepLink.today.url)
            .keylineTint(Theme.plateYellow)
        }
        // A smaller layout for the Smart Stack on Apple Watch and for CarPlay.
        .supplementalActivityFamilies([.small])
    }
}

// MARK: - Lock screen

/// Mirrors the workout card on the Today tab: the ink card, the title, the muscles as plates.
struct WorkoutActivityView: View {
    @Environment(\.activityFamily) private var family
    let state: WorkoutActivityAttributes.ContentState
    /// Finished in the app, or the grouping gap passed without another set.
    let isOver: Bool

    var body: some View {
        Group {
            switch family {
            case .small: small
            default: medium
            }
        }
        // Muscle colors in their dark variants, as on the card in the app.
        .environment(\.colorScheme, .dark)
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(isOver ? Theme.onInk.opacity(0.4) : Theme.plateYellow)
                            .frame(width: 7, height: 7)
                        Text(isOver ? "Finished at \(state.lastSetAt.formatted(date: .omitted, time: .shortened))" : "In progress \(state.since)")
                            .lineLimit(1)
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.onInk.opacity(0.7))

                    Text(state.title)
                        .font(.stamp(.title3, .black))
                        .foregroundStyle(Theme.onInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if !isOver {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("Rest")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.onInk.opacity(0.6))
                        RestClock(since: state.lastSetAt)
                            .font(.stamp(.title2, .heavy))
                            .foregroundStyle(Theme.plateYellow)
                            .lineLimit(1)
                            .multilineTextAlignment(.trailing)
                            // A timer takes all the width it's offered.
                            .frame(width: 100, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            PlateStripe(groups: state.muscleGroups, height: 5)

            WorkoutActivityStats(state: state, isOver: isOver)
        }
        .padding(16)
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Circle()
                    .fill(isOver ? Theme.onInk.opacity(0.4) : Theme.plateYellow)
                    .frame(width: 6, height: 6)
                Text(state.title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.onInk)
                    .lineLimit(1)
            }
            Group {
                if isOver {
                    Text("Finished")
                } else {
                    RestClock(since: state.lastSetAt)
                }
            }
            .font(.stamp(.title3, .heavy))
            .foregroundStyle(isOver ? Theme.onInk : Theme.plateYellow)
            .lineLimit(1)
            Text(isOver ? "\(state.setCount), \(state.duration)" : "Rest, \(state.setCount) so far")
                .font(.caption2)
                .foregroundStyle(Theme.onInk.opacity(0.6))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
    }
}

/// Sets and weight lifted, then the last set while the workout runs or its length once it's over.
struct WorkoutActivityStats: View {
    let state: WorkoutActivityAttributes.ContentState
    let isOver: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 22) {
            stat("\(state.sets)", state.sets == 1 ? "set" : "sets")
            stat(state.volume, "lifted")
            if isOver {
                stat(state.duration, "time")
            } else {
                stat(state.lastSet, state.lastExercise)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.stamp(.headline, .heavy))
                .foregroundStyle(Theme.onInk)
                .monospacedDigit()
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.onInk.opacity(0.6))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }
}

/// Time since the last set, counting up on its own between updates, like the rest timer in the app.
struct RestClock: View {
    let since: Date

    var body: some View {
        Text(timerInterval: since...Date.distantFuture, countsDown: false, showsHours: false)
            .monospacedDigit()
    }
}

// MARK: - Helpers

extension ActivityViewContext<WorkoutActivityAttributes> {
    /// Finished from the app, or stale: the grouping gap passed, so the next set starts a new workout.
    var isOver: Bool { state.isFinished || isStale }
}

extension WorkoutActivityAttributes.ContentState {
    var muscleGroups: [MuscleGroup] { muscles.compactMap(MuscleGroup.init(rawValue:)) }

    /// "since 5:42 PM"
    var since: String { "since \(startedAt.formatted(date: .omitted, time: .shortened))" }

    /// From the first set to the last: "52 min"
    var duration: String { Fmt.duration(lastSetAt.timeIntervalSince(startedAt)) }

    /// "12 sets"
    var setCount: String { "\(sets) \(sets == 1 ? "set" : "sets")" }
}

// MARK: - Previews

extension WorkoutActivityAttributes.ContentState {
    static let preview = WorkoutActivityAttributes.ContentState(
        title: "Back & Biceps",
        startedAt: .now.addingTimeInterval(-38 * 60),
        lastSetAt: .now.addingTimeInterval(-83),
        sets: 12,
        volume: "4.3 t",
        muscles: [MuscleGroup.back, .biceps, .forearms].map(\.rawValue),
        lastExercise: "Barbell row",
        lastSet: "80 kg × 8",
        isFinished: false
    )

    static var previewFinished: WorkoutActivityAttributes.ContentState {
        var state = preview
        state.isFinished = true
        return state
    }
}

#Preview("Lock screen", as: .content, using: WorkoutActivityAttributes(workoutID: "preview")) {
    WorkoutActivityWidget()
} contentStates: {
    WorkoutActivityAttributes.ContentState.preview
    WorkoutActivityAttributes.ContentState.previewFinished
}

#Preview("Dynamic Island", as: .dynamicIsland(.expanded), using: WorkoutActivityAttributes(workoutID: "preview")) {
    WorkoutActivityWidget()
} contentStates: {
    WorkoutActivityAttributes.ContentState.preview
}

#Preview("Compact", as: .dynamicIsland(.compact), using: WorkoutActivityAttributes(workoutID: "preview")) {
    WorkoutActivityWidget()
} contentStates: {
    WorkoutActivityAttributes.ContentState.preview
}
