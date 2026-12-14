//
//  DemoData.swift
//  fit
//
//  Sample training history for previews and the `-demo` launch argument:
//  12 weeks of push / pull / legs with a holiday gap, steady progress on most
//  lifts, a few plateaus, and calves quietly dropped from the plan.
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
        /// Added after every `block` performances.
        let stepKg: Double
        let reps: [Int]
        var block = 4
        /// Every nth performance is a heavy day: more weight, fewer reps.
        var heavyEvery: Int? = nil
        /// After this many performances the lift stops progressing.
        var stallAfter: Int? = nil
        /// Dropped from the plan after this many performances.
        var lastTime: Int? = nil
        /// Only on alternating days (0 = A day, 1 = B day).
        var dayParity: Int? = nil
        /// Bodyweight lifts progress in reps instead of weight.
        var repsProgress = false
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

        func v(_ e: Exercise, _ i: Int) -> ExerciseVariant? {
            let variants = e.sortedVariants
            return i < variants.count ? variants[i] : nil
        }

        let push = [
            Plan(exercise: bench, variant: v(bench, 0), baseKg: 70, stepKg: 2.5, reps: [8, 8, 8, 7], block: 3, heavyEvery: 4),
            Plan(exercise: incline, variant: v(incline, 0), baseKg: 24, stepKg: 2, reps: [10, 9, 8], dayParity: 0),
            Plan(exercise: ohp, variant: v(ohp, 0), baseKg: 40, stepKg: 2.5, reps: [8, 7, 6], block: 2, stallAfter: 3, dayParity: 1),
            Plan(exercise: fly, variant: v(fly, 0), baseKg: 15, stepKg: 2.5, reps: [12, 12, 12], block: 5),
            Plan(exercise: lateral, variant: v(lateral, 0), baseKg: 10, stepKg: 1, reps: [15, 12, 12], block: 3, stallAfter: 5),
            Plan(exercise: pushdown, variant: v(pushdown, 0), baseKg: 22.5, stepKg: 2.5, reps: [12, 10, 10]),
        ]
        let pull = [
            Plan(exercise: pullUp, variant: v(pullUp, 0), baseKg: 0, stepKg: 0, reps: [8, 7, 6], repsProgress: true),
            Plan(exercise: row, variant: v(row, 0), baseKg: 50, stepKg: 2.5, reps: [10, 10, 9, 9], block: 3),
            Plan(exercise: pulldown, variant: v(pulldown, 0), baseKg: 55, stepKg: 2.5, reps: [10, 9, 9]),
            Plan(exercise: curl, variant: v(curl, 0), baseKg: 12, stepKg: 1, reps: [12, 10, 9]),
            Plan(exercise: legRaise, variant: v(legRaise, 0), baseKg: 0, stepKg: 0, reps: [10, 9], repsProgress: true),
        ]
        let legs = [
            Plan(exercise: squat, variant: v(squat, 0), baseKg: 85, stepKg: 2.5, reps: [6, 6, 6, 5], block: 2, heavyEvery: 4),
            Plan(exercise: rdl, variant: v(rdl, 0), baseKg: 75, stepKg: 2.5, reps: [8, 8, 8], block: 3),
            Plan(exercise: legExt, variant: nil, baseKg: 40, stepKg: 2.5, reps: [12, 12, 10]),
            Plan(exercise: calf, variant: v(calf, 0), baseKg: 55, stepKg: 5, reps: [15, 12, 12], block: 3, lastTime: 6),
        ]
        let rotation = [push, pull, legs]

        // Session days: every 2–3 days over 12 weeks, with a holiday 6–7 weeks ago.
        var daysAgo: [Int] = []
        var day = 84, gapIndex = 0
        let gaps = [2, 2, 3]
        while day >= 2 {
            if !(43...52).contains(day) { daysAgo.append(day) }
            day -= gaps[gapIndex % gaps.count]
            gapIndex += 1
        }

        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        var dayCount = [0, 0, 0]
        var performed: [String: Int] = [:]

        // Realistic blocks: add weight and drop a rep, then build the reps back up.
        func weightAndReps(_ plan: Plan, time: Int, setIndex: Int) -> (Double, Int) {
            let effective = min(time, plan.stallAfter ?? .max)
            var weight = plan.baseKg + plan.stepKg * Double(effective / plan.block)
            let pattern = [-1, 0, 0, 1, 0, 1, 0, 1]
            var reps = plan.reps[setIndex] + pattern[(effective % plan.block) % pattern.count]
            if plan.repsProgress { reps += effective / 3 }
            if let stall = plan.stallAfter, time > stall {
                reps -= [0, 1, 0, 1][time % 4] // grinding: matches or misses, never beats
            }
            if time % 7 == 5 { reps -= 1 } // an off day now and then
            if let heavy = plan.heavyEvery, time % heavy == heavy - 1 {
                weight += plan.stepKg * 3
                reps = max(2, plan.reps[setIndex] - 3 - setIndex % 2)
            }
            return (weight, max(1, reps))
        }

        for (index, days) in daysAgo.enumerated() {
            let kind = index % 3
            let dayNumber = dayCount[kind]
            dayCount[kind] += 1
            let start = cal.date(byAdding: .day, value: -days, to: today)!
                .addingTimeInterval(18 * 3600 + Double(index % 4) * 900)
            let workout = Workout(startedAt: start)
            context.insert(workout)
            var clock = start

            for plan in rotation[kind] {
                if let parity = plan.dayParity, dayNumber % 2 != parity { continue }
                let key = ExerciseBlock.key(plan.exercise, plan.variant)
                let time = performed[key, default: 0]
                if let lastTime = plan.lastTime, time > lastTime { continue }
                performed[key] = time + 1

                for setIndex in plan.reps.indices {
                    let (weight, reps) = weightAndReps(plan, time: time, setIndex: setIndex)
                    let set = SetEntry(weightKg: weight, reps: reps, timestamp: clock)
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
        let lateralPlan = push[4], benchPlan = push[0]
        func next(_ plan: Plan, _ setIndex: Int) -> (Double, Int) {
            weightAndReps(plan, time: performed[ExerciseBlock.key(plan.exercise, plan.variant), default: 0], setIndex: setIndex)
        }
        let todaySets: [(Plan, Int, TimeInterval)] = [
            (lateralPlan, 0, -26), (lateralPlan, 1, -23), (lateralPlan, 2, -20),
            (benchPlan, 0, -9), (benchPlan, 1, -2.6),
        ]
        for (plan, setIndex, minutes) in todaySets {
            let (kg, reps) = next(plan, setIndex)
            let exercise = plan.exercise, variant = plan.variant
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
