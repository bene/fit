//
//  SampleData.swift
//  fitWidgets
//
//  Plausible training for the widget gallery, before the app has saved real training.
//

import Foundation

extension TrainingLog {
    /// Ten weeks of push, pull and legs, ending today.
    static func sample(now: Date = .now) -> TrainingLog {
        struct Plan {
            let name: String
            let variant: String?
            let muscles: [MuscleGroup]
            let day: Int
            let startKg: Double
            let stepKg: Double
            let reps: Int
            /// Sessions after which the lift stops improving.
            var stallAfter: Int? = nil
        }
        let plans = [
            Plan(name: "Bench press", variant: "Barbell", muscles: [.chest, .triceps, .shoulders], day: 0, startKg: 70, stepKg: 1.25, reps: 5),
            Plan(name: "Overhead press", variant: "Barbell", muscles: [.shoulders, .triceps], day: 0, startKg: 42.5, stepKg: 1.25, reps: 6, stallAfter: 4),
            Plan(name: "Row", variant: "Cable", muscles: [.back, .biceps], day: 1, startKg: 55, stepKg: 1.5, reps: 10),
            Plan(name: "Pull-up", variant: "Bodyweight", muscles: [.back, .biceps], day: 1, startKg: 0, stepKg: 0, reps: 6),
            Plan(name: "Back squat", variant: "Barbell", muscles: [.quads, .glutes, .hamstrings], day: 2, startKg: 95, stepKg: 2.5, reps: 5),
            Plan(name: "Romanian deadlift", variant: "Barbell", muscles: [.hamstrings, .glutes], day: 2, startKg: 80, stepKg: 2, reps: 8),
        ]

        let calendar = Calendar.current
        let first = calendar.startOfDay(for: now.addingTimeInterval(-69 * 86400))
        var entries: [Entry] = []
        var sessions = Array(repeating: [Session](), count: plans.count)
        var lastTrained: [MuscleGroup: Date] = [:]

        for index in 0..<30 {
            let offset = index * 2 + index / 3
            guard let day = calendar.date(byAdding: .day, value: offset, to: first),
                  let start = calendar.date(byAdding: .hour, value: 18, to: day), start <= now else { continue }
            var volume = 0.0
            var muscleSets: [MuscleGroup: Double] = [:]
            var sets = 0
            for (planIndex, plan) in plans.enumerated() where plan.day == index % 3 {
                let count = sessions[planIndex].count
                let steps = Double(min(count, plan.stallAfter ?? count))
                let weight = plan.startKg + plan.stepKg * steps
                let reps = plan.startKg == 0 ? plan.reps + count / 2 : plan.reps
                let metric = plan.startKg == 0 ? Double(reps) : SetEntry.estimatedOneRepMax(weightKg: weight, reps: reps)
                let best = sessions[planIndex].map(\.metric).max()
                sessions[planIndex].append(Session(date: start, metric: metric, previousBest: best, topWeightKg: weight, topReps: reps))

                sets += 4
                volume += weight * Double(reps) * 4
                for (rank, group) in plan.muscles.enumerated() {
                    muscleSets[group, default: 0] += rank == 0 ? 4 : 2
                    lastTrained[group] = start
                }
            }
            let week = calendar.dateInterval(of: .weekOfYear, for: start)?.start ?? day
            entries.append(Entry(start: start, week: week, sets: sets, volumeKg: volume, muscleSets: muscleSets))
        }

        let lifts = plans.enumerated().map { index, plan -> Lift in
            let history = sessions[index]
            // The first session that reached the best: max(by:) keeps the first of equals.
            let bestIndex = history.indices.max { history[$0].metric < history[$1].metric }
            return Lift(
                id: "sample-\(index)",
                exerciseName: plan.name,
                variantName: plan.variant,
                hasOtherVariants: false,
                primaryGroup: plan.muscles.first,
                isBodyweight: plan.startKg == 0,
                usesWeight: plan.startKg > 0,
                sessions: history,
                bestIndex: bestIndex
            )
        }
        return TrainingLog(workouts: entries, lifts: lifts, lastTrained: lastTrained)
    }
}
