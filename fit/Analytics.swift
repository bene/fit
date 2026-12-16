//
//  Analytics.swift
//  fit
//
//  Turns raw sets into progress: records, trends, stalls, muscle balance
//  and training consistency.
//

import Foundation
import SwiftData

// MARK: - Lift history

/// A set's values, read from the store once so sorting and grouping stay in memory.
struct SetSnapshot {
    let entry: SetEntry
    let timestamp: Date
    let weightKg: Double
    let reps: Int

    init(_ entry: SetEntry) {
        self.entry = entry
        timestamp = entry.timestamp
        weightKg = entry.weightKg
        reps = entry.reps
    }

    /// Estimated 1 rep max in kg, or reps for bodyweight-only lifts.
    func metric(_ usesWeight: Bool) -> Double {
        usesWeight ? SetEntry.estimatedOneRepMax(weightKg: weightKg, reps: reps) : Double(reps)
    }
}

/// One exercise + variant in one workout.
struct LiftSession: Identifiable {
    let workout: Workout
    let sets: [SetEntry]
    let top: SetEntry
    /// Estimated 1 rep max in kg, or best reps for bodyweight-only lifts.
    let metric: Double
    /// The best metric before this session; nil for the first session.
    let previousBest: Double?
    let date: Date
    let heaviestKg: Double
    let volumeKg: Double
    let totalReps: Int

    var id: PersistentIdentifier { workout.persistentModelID }
    var isRecord: Bool { previousBest.map { metric > $0 + 0.001 } ?? false }

    /// `snapshots` must be sorted by time.
    fileprivate init?(workout: Workout, snapshots: [SetSnapshot], usesWeight: Bool, previousBest: Double?) {
        guard let first = snapshots.first,
              let top = snapshots.max(by: { $0.metric(usesWeight) < $1.metric(usesWeight) }) else { return nil }
        self.workout = workout
        self.sets = snapshots.map(\.entry)
        self.top = top.entry
        self.metric = top.metric(usesWeight)
        self.previousBest = previousBest
        self.date = first.timestamp
        self.heaviestKg = snapshots.map(\.weightKg).max() ?? 0
        self.volumeKg = snapshots.reduce(0) { $0 + $1.weightKg * Double($1.reps) }
        self.totalReps = snapshots.reduce(0) { $0 + $1.reps }
    }
}

/// Every session of one exercise + variant, oldest first, with records marked.
struct LiftHistory: Identifiable {
    let id: String
    let exercise: Exercise
    let variant: ExerciseVariant?
    /// False for lifts only ever done at bodyweight: progress is then measured in reps.
    let usesWeight: Bool
    let sessions: [LiftSession]
    /// The first session that reached the all-time best.
    let bestSession: LiftSession?
    let sessionsSinceBest: Int

    /// "Bench press (barbell)"
    var name: String {
        guard let variant else { return exercise.name }
        return "\(exercise.name) (\(variant.name.lowercased()))"
    }

    /// Builds the history from sets in any order. Deleted sets and sets outside a workout are skipped.
    init(exercise: Exercise, variant: ExerciseVariant?, sets: [SetEntry]) {
        var byWorkout: [PersistentIdentifier: (workout: Workout, snapshots: [SetSnapshot])] = [:]
        for set in sets where !set.isDeleted {
            guard let workout = set.workout else { continue }
            byWorkout[workout.persistentModelID, default: (workout, [])].snapshots.append(SetSnapshot(set))
        }
        self.init(
            exercise: exercise,
            variant: variant,
            workouts: byWorkout.values.map { ($0.workout, $0.snapshots.sorted { $0.timestamp < $1.timestamp }) }
        )
    }

    /// `workouts` holds each workout's sets of this lift, sorted by time.
    fileprivate init(exercise: Exercise, variant: ExerciseVariant?, workouts: [(workout: Workout, snapshots: [SetSnapshot])]) {
        self.id = ExerciseBlock.key(exercise, variant)
        self.exercise = exercise
        self.variant = variant
        let usesWeight = workouts.contains { $0.snapshots.contains { $0.weightKg > 0 } }
        self.usesWeight = usesWeight

        let ordered = workouts
            .filter { !$0.snapshots.isEmpty }
            .sorted { $0.snapshots[0].timestamp < $1.snapshots[0].timestamp }
        var sessions: [LiftSession] = []
        var best: Double?
        var bestIndex: Int?
        for (workout, snapshots) in ordered {
            guard let session = LiftSession(workout: workout, snapshots: snapshots, usesWeight: usesWeight, previousBest: best) else { continue }
            if bestIndex.map({ session.metric > sessions[$0].metric }) ?? true { bestIndex = sessions.count }
            sessions.append(session)
            best = max(best ?? session.metric, session.metric)
        }
        self.sessions = sessions
        self.bestSession = bestIndex.map { sessions[$0] }
        self.sessionsSinceBest = bestIndex.map { sessions.count - 1 - $0 } ?? 0
    }

    /// Change in the metric per 30 days, from a least-squares fit over recent sessions.
    func monthlyRate(since start: Date) -> Double? {
        let points = sessions.filter { $0.date >= start }
        guard points.count >= 3, let first = points.first?.date, let last = points.last?.date,
              last.timeIntervalSince(first) >= 14 * 86400 else { return nil }
        let xs = points.map { $0.date.timeIntervalSince(first) / 86400 }
        let ys = points.map(\.metric)
        let meanX = xs.reduce(0, +) / Double(xs.count)
        let meanY = ys.reduce(0, +) / Double(ys.count)
        var covariance = 0.0, variance = 0.0
        for (x, y) in zip(xs, ys) {
            covariance += (x - meanX) * (y - meanY)
            variance += (x - meanX) * (x - meanX)
        }
        guard variance > 0 else { return nil }
        return covariance / variance * 30
    }
}

// MARK: - Training log

extension TrainingLog {
    /// The log plus each lift's models, so the app can open the exercise behind a lift id.
    struct Built {
        let log: TrainingLog
        let models: [String: (exercise: Exercise, variant: ExerciseVariant?)]
    }

    /// Reads the whole history from the store once.
    static func build(from all: [Workout], calendar: Calendar = .current) -> Built {
        struct LiftKey: Hashable {
            let exercise: PersistentIdentifier
            let variant: PersistentIdentifier?
        }
        typealias Group = (exercise: Exercise, variant: ExerciseVariant?, workouts: [(workout: Workout, snapshots: [SetSnapshot])])

        var entries: [Entry] = []
        var groups: [LiftKey: Group] = [:]
        var musclesByExercise: [PersistentIdentifier: [MuscleGroup]] = [:]
        var lastTrained: [MuscleGroup: Date] = [:]

        for workout in all where !workout.isDeleted {
            var sets: [(snapshot: SetSnapshot, exercise: Exercise?, variant: ExerciseVariant?)] = []
            for set in workout.sets ?? [] where !set.isDeleted {
                sets.append((SetSnapshot(set), set.exercise, set.variant))
            }
            guard !sets.isEmpty else { continue }
            sets.sort { $0.snapshot.timestamp < $1.snapshot.timestamp }

            var volume = 0.0
            var muscleSets: [MuscleGroup: Double] = [:]
            var perLift: [LiftKey: [SetSnapshot]] = [:]
            for (snapshot, exercise, variant) in sets {
                volume += snapshot.weightKg * Double(snapshot.reps)
                guard let exercise else { continue }
                let exerciseID = exercise.persistentModelID
                let muscles: [MuscleGroup]
                if let known = musclesByExercise[exerciseID] {
                    muscles = known
                } else {
                    muscles = exercise.muscleGroups
                    musclesByExercise[exerciseID] = muscles
                }
                for (index, group) in muscles.enumerated() {
                    muscleSets[group, default: 0] += index == 0 ? 1 : 0.5
                    lastTrained[group] = max(lastTrained[group] ?? .distantPast, snapshot.timestamp)
                }
                let key = LiftKey(exercise: exerciseID, variant: variant?.persistentModelID)
                if groups[key] == nil { groups[key] = (exercise, variant, []) }
                perLift[key, default: []].append(snapshot)
            }
            for (key, snapshots) in perLift {
                groups[key]?.workouts.append((workout, snapshots))
            }

            let start = workout.startedAt
            let week = calendar.dateInterval(of: .weekOfYear, for: start)?.start ?? calendar.startOfDay(for: start)
            entries.append(Entry(start: start, week: week, sets: sets.count, volumeKg: volume, muscleSets: muscleSets))
        }

        var models: [String: (exercise: Exercise, variant: ExerciseVariant?)] = [:]
        let lifts = groups.map { key, group -> Lift in
            let history = LiftHistory(exercise: group.exercise, variant: group.variant, workouts: group.workouts)
            let id = LiftReference(exercise: key.exercise, variant: key.variant).id
            models[id] = (group.exercise, group.variant)
            return Lift(
                id: id,
                exerciseName: group.exercise.name,
                variantName: group.variant?.name,
                hasOtherVariants: group.exercise.sortedVariants.count > 1,
                primaryGroup: group.exercise.primaryGroup,
                isBodyweight: group.variant?.equipment == .bodyweight,
                usesWeight: history.usesWeight,
                sessions: history.sessions.map {
                    Session(date: $0.date, metric: $0.metric, previousBest: $0.previousBest,
                            topWeightKg: $0.top.weightKg, topReps: $0.top.reps)
                },
                bestIndex: history.bestSession.map { _ in history.sessions.count - 1 - history.sessionsSinceBest }
            )
        }

        let log = TrainingLog(
            workouts: entries.sorted { $0.start < $1.start },
            // A stable order, so an unchanged history saves byte for byte the same.
            lifts: lifts.sorted { $0.id < $1.id },
            lastTrained: lastTrained
        )
        return Built(log: log, models: models)
    }
}

/// Which exercise and variant a lift is, in a form that survives a trip through a widget link.
struct LiftReference: Codable, Hashable {
    let exercise: PersistentIdentifier
    let variant: PersistentIdentifier?

    /// URL-safe text.
    var id: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = (try? encoder.encode(self)) ?? Data()
        return data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    init(exercise: PersistentIdentifier, variant: PersistentIdentifier?) {
        self.exercise = exercise
        self.variant = variant
    }

    init?(id: String) {
        var base64 = id.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        guard let data = Data(base64Encoded: base64),
              let reference = try? JSONDecoder().decode(LiftReference.self, from: data) else { return nil }
        self = reference
    }

    /// The exercise and variant, if they still exist.
    func resolve(in context: ModelContext) -> (Exercise, ExerciseVariant?)? {
        let exerciseID = exercise
        guard let exercise = try? context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.persistentModelID == exerciseID })).first else {
            return nil
        }
        guard let variantID = variant else { return (exercise, nil) }
        let variant = exercise.sortedVariants.first { $0.persistentModelID == variantID }
        return (exercise, variant)
    }
}

/// Keeps the training log between renders, so switching ranges only filters what was read once.
/// The log is read again when the list of workouts changes, or when anything read while
/// building it changes (a new set, an edited exercise).
@Observable
final class ProgressStore {
    /// Bumped when the log goes stale. Views that build reports read it, so they render again.
    private(set) var revision = 0

    @ObservationIgnored private var built: TrainingLog.Built?
    @ObservationIgnored private var source: [PersistentIdentifier] = []
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var reports: [ProgressRange: ProgressReport] = [:]
    @ObservationIgnored private var reportsDay = Date.distantPast

    func report(for workouts: [Workout], range: ProgressRange, now: Date = .now) -> ProgressReport {
        _ = revision
        let ids = workouts.map(\.persistentModelID)
        if built == nil || ids != source {
            generation += 1
            let current = generation
            built = withObservationTracking {
                TrainingLog.build(from: workouts)
            } onChange: { [weak self] in
                let store = self
                Task { @MainActor in store?.invalidate(current) }
            }
            source = ids
            reports = [:]
        }
        // "Last trained 3 days ago" and the current week move with the date.
        let day = Calendar.current.startOfDay(for: now)
        if day != reportsDay {
            reports = [:]
            reportsDay = day
        }
        if let report = reports[range] { return report }
        let report = ProgressReport(log: built?.log ?? .empty, range: range, now: now)
        reports[range] = report
        return report
    }

    /// Where tapping a lift in the report goes.
    func route(for liftID: String?) -> Route? {
        guard let liftID, let models = built?.models[liftID] else { return nil }
        return .exercise(models.exercise, models.variant)
    }

    private func invalidate(_ current: Int) {
        guard current == generation, built != nil else { return }
        built = nil
        revision += 1
    }
}
