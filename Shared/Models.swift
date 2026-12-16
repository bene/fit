//
//  Models.swift
//  fit
//

import Foundation
import SwiftData

// MARK: - Muscle groups & equipment

enum MuscleGroup: String, CaseIterable, Identifiable, Codable, CodingKeyRepresentable {
    case chest, back, shoulders, biceps, triceps, forearms, core, quads, hamstrings, glutes, calves

    var id: String { rawValue }

    var name: String {
        switch self {
        case .chest: "Chest"
        case .back: "Back"
        case .shoulders: "Shoulders"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .forearms: "Forearms"
        case .core: "Core"
        case .quads: "Quads"
        case .hamstrings: "Hamstrings"
        case .glutes: "Glutes"
        case .calves: "Calves"
        }
    }
}

enum Equipment: String, CaseIterable, Identifiable, Codable {
    case barbell, dumbbell, cable, machine, smith, bodyweight, kettlebell, band, other

    var id: String { rawValue }

    var name: String {
        switch self {
        case .barbell: "Barbell"
        case .dumbbell: "Dumbbell"
        case .cable: "Cable"
        case .machine: "Machine"
        case .smith: "Smith machine"
        case .bodyweight: "Bodyweight"
        case .kettlebell: "Kettlebell"
        case .band: "Band"
        case .other: "Other"
        }
    }

    var symbol: String {
        switch self {
        case .barbell: "figure.strengthtraining.traditional"
        case .dumbbell: "dumbbell.fill"
        case .cable: "cable.connector"
        case .machine: "gearshape.2.fill"
        case .smith: "square.split.1x2.fill"
        case .bodyweight: "figure.core.training"
        case .kettlebell: "figure.strengthtraining.functional"
        case .band: "lasso"
        case .other: "circle.dashed"
        }
    }

    /// Equipment loaded with plates on a bar: shows the plate calculator.
    var usesPlates: Bool { self == .barbell || self == .smith }
}

// MARK: - Exercise

@Model
final class Exercise {
    var name: String = ""
    /// Stored in the order the user picked them; the first one is the primary group.
    var muscleGroupsRaw: [String] = []
    var notes: String = ""
    var createdAt: Date = Date.now

    @Relationship(deleteRule: .cascade, inverse: \ExerciseVariant.exercise)
    var variants: [ExerciseVariant]? = []

    @Relationship(deleteRule: .cascade, inverse: \SetEntry.exercise)
    var sets: [SetEntry]? = []

    init(name: String, muscleGroups: [MuscleGroup] = [], notes: String = "") {
        self.name = name
        self.muscleGroupsRaw = muscleGroups.map(\.rawValue)
        self.notes = notes
        self.createdAt = .now
    }

    var muscleGroups: [MuscleGroup] {
        get { muscleGroupsRaw.compactMap(MuscleGroup.init(rawValue:)) }
        set { muscleGroupsRaw = newValue.map(\.rawValue) }
    }

    var primaryGroup: MuscleGroup? { muscleGroups.first }

    var sortedVariants: [ExerciseVariant] {
        (variants ?? []).sorted { $0.createdAt < $1.createdAt }
    }

    var allSets: [SetEntry] { sets ?? [] }

    var lastPerformed: Date? { allSets.map(\.timestamp).max() }
}

// MARK: - Variant

@Model
final class ExerciseVariant {
    var name: String = ""
    var equipmentRaw: String = Equipment.other.rawValue
    var createdAt: Date = Date.now
    var exercise: Exercise?

    /// Deleting a variant keeps its history; those sets simply lose the variant label.
    @Relationship(deleteRule: .nullify, inverse: \SetEntry.variant)
    var sets: [SetEntry]? = []

    init(name: String, equipment: Equipment) {
        self.name = name
        self.equipmentRaw = equipment.rawValue
        self.createdAt = .now
    }

    var equipment: Equipment {
        get { Equipment(rawValue: equipmentRaw) ?? .other }
        set { equipmentRaw = newValue.rawValue }
    }
}

// MARK: - Set

@Model
final class SetEntry {
    var weightKg: Double = 0
    var reps: Int = 0
    var timestamp: Date = Date.now
    var exercise: Exercise?
    var variant: ExerciseVariant?
    var workout: Workout?

    init(weightKg: Double, reps: Int, timestamp: Date = .now) {
        self.weightKg = weightKg
        self.reps = reps
        self.timestamp = timestamp
    }

    var volumeKg: Double { weightKg * Double(reps) }

    /// Epley estimate. Good enough to compare sets with different rep counts.
    var estimatedOneRepMax: Double { Self.estimatedOneRepMax(weightKg: weightKg, reps: reps) }

    static func estimatedOneRepMax(weightKg: Double, reps: Int) -> Double {
        guard reps > 1 else { return weightKg }
        return weightKg * (1 + Double(reps) / 30)
    }
}

// MARK: - Workout

@Model
final class Workout {
    var startedAt: Date = Date.now
    var endedAt: Date = Date.now
    var customTitle: String = ""
    var notes: String = ""
    /// Set when the user ends the workout early, so the next set starts a fresh one.
    var isFinished: Bool = false

    @Relationship(deleteRule: .cascade, inverse: \SetEntry.workout)
    var sets: [SetEntry]? = []

    init(startedAt: Date) {
        self.startedAt = startedAt
        self.endedAt = startedAt
    }
}

extension Workout {
    var sortedSets: [SetEntry] {
        (sets ?? []).filter { !$0.isDeleted }.sorted { $0.timestamp < $1.timestamp }
    }

    var duration: TimeInterval { max(0, endedAt.timeIntervalSince(startedAt)) }

    var totalVolumeKg: Double { sortedSets.reduce(0) { $0 + $1.volumeKg } }

    /// Muscle groups ranked by how many sets hit them (primary group counts fully, others half).
    var muscleBreakdown: [(group: MuscleGroup, weight: Double)] {
        var score: [MuscleGroup: Double] = [:]
        for set in sortedSets {
            guard let groups = set.exercise?.muscleGroups else { continue }
            for (index, group) in groups.enumerated() {
                score[group, default: 0] += index == 0 ? 1 : 0.5
            }
        }
        return score
            .map { (group: $0.key, weight: $0.value) }
            .sorted { $0.weight == $1.weight ? $0.group.rawValue < $1.group.rawValue : $0.weight > $1.weight }
    }

    /// Named after what was trained, e.g. "Chest & Triceps" or "Full body".
    var autoTitle: String {
        let breakdown = muscleBreakdown
        let total = breakdown.reduce(0) { $0 + $1.weight }
        guard total > 0 else { return "Workout" }
        let major = breakdown.filter { $0.weight / total >= 0.18 }.map(\.group)
        let upper: Set<MuscleGroup> = [.chest, .back, .shoulders, .biceps, .triceps, .forearms]
        let lower: Set<MuscleGroup> = [.quads, .hamstrings, .glutes, .calves]
        let share: (Set<MuscleGroup>) -> Double = { groups in
            breakdown.filter { groups.contains($0.group) }.reduce(0) { $0 + $1.weight } / total
        }
        let lowerShare = share(lower), upperShare = share(upper)
        if lowerShare >= 0.25, upperShare >= 0.25 { return "Full body" }
        if lowerShare >= 0.6, major.count >= 2 { return "Legs" }
        let names = Array(major.prefix(3)).map(\.name)
        switch names.count {
        case 0: return breakdown.first?.group.name ?? "Workout"
        case 1: return names[0]
        case 2: return "\(names[0]) & \(names[1])"
        default: return "\(names[0]), \(names[1]) & \(names[2])"
        }
    }

    var title: String { customTitle.isEmpty ? autoTitle : customTitle }

    /// Sets grouped by exercise + variant, in the order they were first performed.
    var blocks: [ExerciseBlock] {
        var order: [String] = []
        var map: [String: ExerciseBlock] = [:]
        for set in sortedSets {
            guard let exercise = set.exercise else { continue }
            let key = ExerciseBlock.key(exercise, set.variant)
            if map[key] == nil {
                order.append(key)
                map[key] = ExerciseBlock(exercise: exercise, variant: set.variant, sets: [])
            }
            map[key]?.sets.append(set)
        }
        return order.compactMap { map[$0] }
    }
}

struct ExerciseBlock: Identifiable {
    let exercise: Exercise
    let variant: ExerciseVariant?
    var sets: [SetEntry]

    var id: String { Self.key(exercise, variant) }

    static func key(_ exercise: Exercise, _ variant: ExerciseVariant?) -> String {
        "\(exercise.persistentModelID.hashValue)-\(variant.map { "\($0.persistentModelID.hashValue)" } ?? "none")"
    }

    var topSet: SetEntry? { sets.max { $0.estimatedOneRepMax < $1.estimatedOneRepMax } }
}
