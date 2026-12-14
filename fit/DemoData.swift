//
//  DemoData.swift
//  fit
//
//  Sample training history for previews and the `-demo` launch argument.
//

import Foundation
import SwiftData

enum DemoData {
    static var previewContainer: ModelContainer = {
        let schema = Schema([Exercise.self, ExerciseVariant.self, SetEntry.self, Workout.self])
        let container = try! ModelContainer(for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        seed(into: container.mainContext)
        return container
    }()

    private struct Plan {
        let exercise: Exercise
        let variant: ExerciseVariant?
        let baseKg: Double
        let stepKg: Double
        let reps: [Int]
    }

    static func seed(into context: ModelContext) {
        func make(_ name: String, _ groups: [MuscleGroup], _ variants: [(String, Equipment)]) -> Exercise {
            let exercise = Exercise(name: name, muscleGroups: groups)
            context.insert(exercise)
            for (offset, item) in variants.enumerated() {
                let variant = ExerciseVariant(name: item.0, equipment: item.1)
                variant.createdAt = Date.now.addingTimeInterval(Double(offset))
                context.insert(variant)
                variant.exercise = exercise
            }
            return exercise
        }

        let bench = make("Bench press", [.chest, .triceps, .shoulders], [("Barbell", .barbell), ("Dumbbell", .dumbbell)])
        let incline = make("Incline press", [.chest, .shoulders], [("Dumbbell", .dumbbell), ("Smith machine", .smith)])
        let fly = make("Chest fly", [.chest], [("Cable", .cable), ("Machine", .machine)])
        let ohp = make("Overhead press", [.shoulders, .triceps], [("Barbell", .barbell), ("Dumbbell", .dumbbell)])
        let lateral = make("Lateral raise", [.shoulders], [("Dumbbell", .dumbbell), ("Cable", .cable)])
        let pushdown = make("Triceps pushdown", [.triceps], [("Rope", .cable), ("Straight bar", .cable)])
        let squat = make("Back squat", [.quads, .glutes, .core], [("Barbell", .barbell)])
        let rdl = make("Romanian deadlift", [.hamstrings, .glutes, .back], [("Barbell", .barbell), ("Dumbbell", .dumbbell)])
        let legExt = make("Leg extension", [.quads], [])
        let calf = make("Calf raise", [.calves], [("Standing", .machine), ("Seated", .machine)])
        let pullUp = make("Pull-up", [.back, .biceps], [("Bodyweight", .bodyweight)])
        let row = make("Row", [.back, .biceps, .forearms], [("Cable", .cable), ("Barbell", .barbell)])
        let pulldown = make("Lat pulldown", [.back, .biceps], [("Cable", .cable)])
        let curl = make("Biceps curl", [.biceps, .forearms], [("Dumbbell", .dumbbell), ("Cable", .cable), ("EZ bar", .barbell)])
        let legRaise = make("Hanging leg raise", [.core], [("Bodyweight", .bodyweight)])
        _ = ohp

        func v(_ e: Exercise, _ i: Int) -> ExerciseVariant? {
            let variants = e.sortedVariants
            return i < variants.count ? variants[i] : nil
        }

        let push = [
            Plan(exercise: bench, variant: v(bench, 0), baseKg: 72.5, stepKg: 2.5, reps: [8, 8, 7]),
            Plan(exercise: incline, variant: v(incline, 0), baseKg: 26, stepKg: 2, reps: [10, 9, 8]),
            Plan(exercise: fly, variant: v(fly, 0), baseKg: 15, stepKg: 2.5, reps: [12, 12]),
            Plan(exercise: lateral, variant: v(lateral, 0), baseKg: 10, stepKg: 1, reps: [15, 12, 12]),
            Plan(exercise: pushdown, variant: v(pushdown, 0), baseKg: 25, stepKg: 2.5, reps: [12, 10, 10]),
        ]
        let pull = [
            Plan(exercise: pullUp, variant: v(pullUp, 0), baseKg: 0, stepKg: 0, reps: [10, 8, 7]),
            Plan(exercise: row, variant: v(row, 0), baseKg: 55, stepKg: 2.5, reps: [10, 10, 9]),
            Plan(exercise: pulldown, variant: v(pulldown, 0), baseKg: 60, stepKg: 2.5, reps: [10, 9]),
            Plan(exercise: curl, variant: v(curl, 0), baseKg: 14, stepKg: 1, reps: [12, 10, 9]),
            Plan(exercise: legRaise, variant: v(legRaise, 0), baseKg: 0, stepKg: 0, reps: [12, 10]),
        ]
        let legs = [
            Plan(exercise: squat, variant: v(squat, 0), baseKg: 92.5, stepKg: 2.5, reps: [6, 6, 5]),
            Plan(exercise: rdl, variant: v(rdl, 0), baseKg: 80, stepKg: 2.5, reps: [8, 8]),
            Plan(exercise: legExt, variant: nil, baseKg: 45, stepKg: 2.5, reps: [12, 12, 10]),
            Plan(exercise: calf, variant: v(calf, 0), baseKg: 60, stepKg: 5, reps: [15, 12, 12]),
        ]

        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let daysAgo = [33, 31, 29, 26, 24, 22, 19, 17, 15, 12, 10, 8, 5, 3]
        let rotation = [push, pull, legs]
        var occurrences = [0, 0, 0]

        for (index, days) in daysAgo.enumerated() {
            let kind = index % 3
            let occurrence = occurrences[kind]
            occurrences[kind] += 1
            let start = cal.date(byAdding: .day, value: -days, to: today)!.addingTimeInterval(18 * 3600 + Double(index % 4) * 900)
            let workout = Workout(startedAt: start)
            context.insert(workout)
            var clock = start
            for plan in rotation[kind] {
                let weight = plan.baseKg + plan.stepKg * Double(occurrence / 2)
                for reps in plan.reps {
                    let set = SetEntry(weightKg: weight, reps: reps + (occurrence % 2), timestamp: clock)
                    context.insert(set)
                    set.exercise = plan.exercise
                    set.variant = plan.variant
                    set.workout = workout
                    workout.endedAt = clock
                    clock.addTimeInterval(170)
                }
                clock.addTimeInterval(120)
            }
        }

        // Today's workout, in progress: lateral raises done, two bench sets in.
        let now = Date.now
        let current = Workout(startedAt: now.addingTimeInterval(-26 * 60))
        context.insert(current)
        let todaySets: [(Exercise, ExerciseVariant?, Double, Int, TimeInterval)] = [
            (lateral, v(lateral, 0), 12, 14, -26), (lateral, v(lateral, 0), 12, 13, -23), (lateral, v(lateral, 0), 12, 12, -20),
            (bench, v(bench, 0), 80, 8, -9), (bench, v(bench, 0), 80, 8, -2.6),
        ]
        for (exercise, variant, kg, reps, minutes) in todaySets {
            let set = SetEntry(weightKg: kg, reps: reps, timestamp: now.addingTimeInterval(minutes * 60))
            context.insert(set)
            set.exercise = exercise
            set.variant = variant
            set.workout = current
            current.endedAt = max(current.endedAt, set.timestamp)
        }

        try? context.save()
    }
}
