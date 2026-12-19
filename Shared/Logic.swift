//
//  Logic.swift
//  fit
//
//  Units, formatting, workout auto-grouping and exercise history.
//

import Foundation
import SwiftData

// MARK: - Settings

enum SettingsKey {
    static let unit = "weightUnit"
    static let groupingGapHours = "groupingGapHours"
    static let barWeightKg = "barWeightKg"
}

enum WeightUnit: String, CaseIterable, Identifiable, Codable {
    case kg, lb

    var id: String { rawValue }
    var label: String { rawValue }
    var step: Double { self == .kg ? 2.5 : 5 }

    private static let lbPerKg = 2.2046226218

    func fromKg(_ kg: Double) -> Double {
        switch self {
        case .kg: kg
        case .lb: (kg * Self.lbPerKg * 10).rounded() / 10
        }
    }

    func toKg(_ value: Double) -> Double {
        switch self {
        case .kg: value
        case .lb: value / Self.lbPerKg
        }
    }
}

// MARK: - Formatting

enum Fmt {
    static func number(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)))
    }

    static func weight(_ kg: Double, _ unit: WeightUnit, bodyweight: Bool = false) -> String {
        if bodyweight && kg == 0 { return "BW" }
        let value = number(unit.fromKg(kg))
        return bodyweight ? "+\(value)" : value
    }

    static func weightWithUnit(_ kg: Double, _ unit: WeightUnit, bodyweight: Bool = false) -> String {
        if bodyweight && kg == 0 { return "Bodyweight" }
        return "\(weight(kg, unit, bodyweight: bodyweight)) \(unit.label)"
    }

    static func set(_ set: SetEntry, _ unit: WeightUnit) -> String {
        self.set(weightKg: set.weightKg, reps: set.reps, bodyweight: set.variant?.equipment == .bodyweight, unit)
    }

    /// "80 kg × 5", "+10 kg × 8" or "12 reps" for bodyweight.
    static func set(weightKg: Double, reps: Int, bodyweight: Bool, _ unit: WeightUnit) -> String {
        if bodyweight && weightKg == 0 { return "\(reps) reps" }
        return "\(weightWithUnit(weightKg, unit, bodyweight: bodyweight)) × \(reps)"
    }

    static func volume(_ kg: Double, _ unit: WeightUnit) -> String {
        switch unit {
        case .kg where kg >= 1000:
            return "\((kg / 1000).formatted(.number.precision(.fractionLength(1)))) t"
        default:
            return "\(unit.fromKg(kg).formatted(.number.precision(.fractionLength(0)))) \(unit.label)"
        }
    }

    static func duration(_ interval: TimeInterval) -> String {
        let minutes = Int(interval / 60)
        if minutes < 60 { return "\(minutes) min" }
        return "\(minutes / 60) h \(minutes % 60) min"
    }

    static func clock(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        if total >= 3600 { return String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60) }
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    /// "Today", "Yesterday", "3 days ago", "2 weeks ago", or a date.
    static func daysAgo(_ date: Date, now: Date = .now) -> String {
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: date), to: cal.startOfDay(for: now)).day ?? 0
        switch days {
        case ..<1: return "Today"
        case 1: return "Yesterday"
        case 2..<7: return "\(days) days ago"
        case 7..<14: return "Last week"
        case 14..<35: return "\(days / 7) weeks ago"
        default: return date.formatted(.dateTime.day().month(.abbreviated).year())
        }
    }

    static func dayMonth(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }
}

// MARK: - Auto-grouping

/// Sets are grouped into workouts automatically: a set joins the most recent workout
/// if it was logged within the grouping gap of that workout's last set.
enum WorkoutGrouping {
    static var gap: TimeInterval {
        let hours = UserDefaults.standard.object(forKey: SettingsKey.groupingGapHours) as? Double ?? 3
        return hours * 3600
    }

    static func isActive(_ workout: Workout, at date: Date = .now, gap: TimeInterval = WorkoutGrouping.gap) -> Bool {
        !workout.isFinished && !workout.sortedSets.isEmpty && date.timeIntervalSince(workout.endedAt) <= gap
    }

    static func latestWorkout(in context: ModelContext) -> Workout? {
        var descriptor = FetchDescriptor<Workout>(sortBy: [SortDescriptor(\.endedAt, order: .reverse)])
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    @discardableResult
    static func logSet(
        exercise: Exercise,
        variant: ExerciseVariant?,
        weightKg: Double,
        reps: Int,
        at date: Date = .now,
        in context: ModelContext
    ) -> SetEntry {
        let workout: Workout
        if let latest = latestWorkout(in: context), isActive(latest, at: date) {
            workout = latest
        } else {
            workout = Workout(startedAt: date)
            context.insert(workout)
        }

        let entry = SetEntry(weightKg: weightKg, reps: reps, timestamp: date)
        context.insert(entry)
        entry.exercise = exercise
        entry.variant = variant
        entry.workout = workout
        workout.startedAt = min(workout.startedAt, date)
        workout.endedAt = max(workout.endedAt, date)
        try? context.save()
        return entry
    }

    static func delete(_ set: SetEntry, in context: ModelContext) {
        let workout = set.workout
        context.delete(set)
        try? context.save()
        if let workout { refresh(workout, in: context) }
    }

    /// Recomputes a workout's time span, removing it when no sets remain.
    static func refresh(_ workout: Workout, in context: ModelContext) {
        let remaining = workout.sortedSets
        if let first = remaining.first, let last = remaining.last {
            workout.startedAt = first.timestamp
            workout.endedAt = last.timestamp
        } else {
            context.delete(workout)
        }
        try? context.save()
    }

    static func pruneEmptyWorkouts(in context: ModelContext) {
        let workouts = (try? context.fetch(FetchDescriptor<Workout>())) ?? []
        for workout in workouts where workout.sortedSets.isEmpty {
            context.delete(workout)
        }
        try? context.save()
    }
}

// MARK: - History

/// All sets of one exercise (and variant) that belong to one workout.
struct Session: Identifiable {
    let workout: Workout
    let sets: [SetEntry]

    var id: PersistentIdentifier { workout.persistentModelID }
    var date: Date { sets.first?.timestamp ?? workout.startedAt }
    var topSet: SetEntry? { sets.max { $0.estimatedOneRepMax < $1.estimatedOneRepMax } }
    var volumeKg: Double { sets.reduce(0) { $0 + $1.volumeKg } }
}

enum History {
    /// Sessions newest first. `variant == nil` matches sets without a variant.
    static func sessions(of exercise: Exercise, variant: ExerciseVariant?) -> [Session] {
        let matching = exercise.allSets.filter {
            !$0.isDeleted && $0.workout != nil && $0.variant?.persistentModelID == variant?.persistentModelID
        }
        let grouped = Dictionary(grouping: matching) { $0.workout!.persistentModelID }
        return grouped.values
            .compactMap { sets -> Session? in
                guard let workout = sets.first?.workout else { return nil }
                return Session(workout: workout, sets: sets.sorted { $0.timestamp < $1.timestamp })
            }
            .sorted { $0.date > $1.date }
    }

    static func best(of exercise: Exercise, variant: ExerciseVariant?) -> SetEntry? {
        exercise.allSets
            .filter { !$0.isDeleted && $0.variant?.persistentModelID == variant?.persistentModelID }
            .max { $0.estimatedOneRepMax < $1.estimatedOneRepMax }
    }

    /// The variant to preselect: the one used most recently, else the first one.
    static func defaultVariant(for exercise: Exercise) -> ExerciseVariant? {
        let variants = exercise.sortedVariants
        guard !variants.isEmpty else { return nil }
        let recent = exercise.allSets
            .filter { $0.variant != nil }
            .max { $0.timestamp < $1.timestamp }?
            .variant
        return recent ?? variants.first
    }
}

// MARK: - Plates

struct Plate: Identifiable, Hashable {
    let id = UUID()
    let weight: Double
    let tier: Int // 0 = heaviest
}

enum PlateMath {
    static func denominations(for unit: WeightUnit) -> [Double] {
        unit == .kg ? [25, 20, 15, 10, 5, 2.5, 1.25] : [55, 45, 35, 25, 10, 5, 2.5]
    }

    static func barWeight(kg: Double, in unit: WeightUnit) -> Double {
        guard unit == .lb else { return kg }
        switch kg {
        case 20: return 45
        case 15: return 35
        case 10: return 25
        default: return unit.fromKg(kg).rounded()
        }
    }

    /// Greedy plate breakdown for one side of the bar, in display units.
    static func perSide(total: Double, bar: Double, unit: WeightUnit) -> (plates: [Plate], remainder: Double) {
        var remaining = (total - bar) / 2
        guard remaining > 0 else { return ([], 0) }
        var plates: [Plate] = []
        for (tier, plate) in denominations(for: unit).enumerated() {
            while remaining + 0.0001 >= plate {
                plates.append(Plate(weight: plate, tier: tier))
                remaining -= plate
            }
        }
        return (plates, max(0, remaining))
    }
}
