//
//  Analytics.swift
//  fit
//
//  Turns raw sets into progress: records, trends, stalls, muscle balance
//  and training consistency.
//

import Foundation
import SwiftData

// MARK: - Range

enum ProgressRange: String, CaseIterable, Identifiable {
    case weeks4, weeks12, months6, year

    var id: String { rawValue }

    var weeks: Int {
        switch self {
        case .weeks4: 4
        case .weeks12: 12
        case .months6: 26
        case .year: 52
        }
    }

    var short: String {
        switch self {
        case .weeks4: "4 wk"
        case .weeks12: "12 wk"
        case .months6: "6 mo"
        case .year: "1 yr"
        }
    }

    var phrase: String {
        switch self {
        case .weeks4: "4 weeks"
        case .weeks12: "12 weeks"
        case .months6: "6 months"
        case .year: "year"
        }
    }
}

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

/// The whole history, read from the store once into plain values: everything the progress
/// report needs that doesn't depend on the selected range.
struct TrainingLog {
    struct Entry {
        let start: Date
        /// Start of the calendar week the workout began in.
        let week: Date
        let sets: Int
        let volumeKg: Double
        /// Primary muscle counts a full set, secondary muscles half a set.
        let muscleSets: [MuscleGroup: Double]
    }

    /// Workouts with at least one set, oldest first.
    let workouts: [Entry]
    let lifts: [LiftHistory]
    let lastTrained: [MuscleGroup: Date]

    init(workouts all: [Workout], calendar: Calendar = .current) {
        struct LiftKey: Hashable {
            let exercise: PersistentIdentifier
            let variant: PersistentIdentifier?
        }
        typealias Lift = (exercise: Exercise, variant: ExerciseVariant?, workouts: [(workout: Workout, snapshots: [SetSnapshot])])

        var entries: [Entry] = []
        var lifts: [LiftKey: Lift] = [:]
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
                let groups: [MuscleGroup]
                if let known = musclesByExercise[exerciseID] {
                    groups = known
                } else {
                    groups = exercise.muscleGroups
                    musclesByExercise[exerciseID] = groups
                }
                for (index, group) in groups.enumerated() {
                    muscleSets[group, default: 0] += index == 0 ? 1 : 0.5
                    lastTrained[group] = max(lastTrained[group] ?? .distantPast, snapshot.timestamp)
                }
                let key = LiftKey(exercise: exerciseID, variant: variant?.persistentModelID)
                if lifts[key] == nil { lifts[key] = (exercise, variant, []) }
                perLift[key, default: []].append(snapshot)
            }
            for (key, snapshots) in perLift {
                lifts[key]?.workouts.append((workout, snapshots))
            }

            let start = workout.startedAt
            let week = calendar.dateInterval(of: .weekOfYear, for: start)?.start ?? calendar.startOfDay(for: start)
            entries.append(Entry(start: start, week: week, sets: sets.count, volumeKg: volume, muscleSets: muscleSets))
        }

        self.workouts = entries.sorted { $0.start < $1.start }
        self.lifts = lifts.values.map { LiftHistory(exercise: $0.exercise, variant: $0.variant, workouts: $0.workouts) }
        self.lastTrained = lastTrained
    }
}

/// Keeps the training log between renders, so switching ranges only filters what was read once.
/// The log is read again when the list of workouts changes, or when anything read while
/// building it changes (a new set, an edited exercise).
@Observable
final class ProgressStore {
    /// Bumped when the log goes stale. Views that build reports read it, so they render again.
    private(set) var revision = 0

    @ObservationIgnored private var log: TrainingLog?
    @ObservationIgnored private var source: [PersistentIdentifier] = []
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var reports: [ProgressRange: ProgressReport] = [:]
    @ObservationIgnored private var reportsDay = Date.distantPast

    func report(for workouts: [Workout], range: ProgressRange, now: Date = .now) -> ProgressReport {
        _ = revision
        let ids = workouts.map(\.persistentModelID)
        if log == nil || ids != source {
            generation += 1
            let built = generation
            log = withObservationTracking {
                TrainingLog(workouts: workouts)
            } onChange: { [weak self] in
                Task { @MainActor in self?.invalidate(built) }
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
        let report = ProgressReport(log: log ?? TrainingLog(workouts: []), range: range, now: now)
        reports[range] = report
        return report
    }

    private func invalidate(_ built: Int) {
        guard built == generation, log != nil else { return }
        log = nil
        revision += 1
    }
}

// MARK: - Report

struct ProgressReport {
    struct Totals {
        var workouts = 0
        var sets = 0
        var volumeKg = 0.0
        var records = 0
    }

    struct Week: Identifiable {
        let start: Date
        var volumeKg = 0.0
        var sets = 0
        var workouts = 0
        var id: Date { start }
    }

    struct MuscleLoad: Identifiable {
        let group: MuscleGroup
        /// Primary muscle counts a full set, secondary muscles half a set.
        let weeklySets: Double
        let lastTrained: Date?
        var id: MuscleGroup { group }
    }

    struct Record: Identifiable {
        let lift: LiftHistory
        let session: LiftSession
        var id: PersistentIdentifier { session.top.persistentModelID }
        var gain: Double { session.metric - (session.previousBest ?? session.metric) }
    }

    struct Trend: Identifiable {
        let lift: LiftHistory
        let points: [Double]
        /// Fractional change, e.g. 0.12 for +12%.
        let change: Double
        var id: String { lift.id }
    }

    struct Insight: Identifiable {
        enum Tone { case good, attention, neutral }
        let id: Int
        let symbol: String
        let title: String
        let detail: String
        let tone: Tone
        var route: Route? = nil
    }

    let range: ProgressRange
    let start: Date
    let current: Totals
    let previous: Totals
    let weeks: [Week]
    let streakWeeks: Int
    let workoutsPerWeek: Double
    let previousWorkoutsPerWeek: Double
    let muscles: [MuscleLoad]
    let records: [Record]
    let improving: [Trend]
    let stalled: [Trend]
    let insights: [Insight]
    let hasAnyData: Bool

    init(log: TrainingLog, range: ProgressRange, now: Date = .now) {
        let cal = Calendar.current
        let workouts = log.workouts
        let lifts = log.lifts
        let span = TimeInterval(range.weeks * 7 * 86400)
        let start = now.addingTimeInterval(-span)
        let previousStart = start.addingTimeInterval(-span)
        let inRange = workouts.filter { $0.start >= start }
        let inPrevious = workouts.filter { $0.start >= previousStart && $0.start < start }

        self.range = range
        self.start = start
        self.hasAnyData = !workouts.isEmpty

        // Totals, current vs the equally long period before.
        func totals(_ list: [TrainingLog.Entry], from: Date, to: Date) -> Totals {
            var result = Totals()
            result.workouts = list.count
            result.sets = list.reduce(0) { $0 + $1.sets }
            result.volumeKg = list.reduce(0) { $0 + $1.volumeKg }
            result.records = lifts.reduce(0) { count, lift in
                count + lift.sessions.lazy.filter { $0.isRecord && $0.date >= from && $0.date < to }.count
            }
            return result
        }
        let current = totals(inRange, from: start, to: .distantFuture)
        let previous = totals(inPrevious, from: previousStart, to: start)
        self.current = current
        self.previous = previous
        self.workoutsPerWeek = Double(inRange.count) / Double(range.weeks)
        self.previousWorkoutsPerWeek = Double(inPrevious.count) / Double(range.weeks)

        // Calendar weeks touching the range, empty weeks included.
        func weekStart(_ date: Date) -> Date { cal.dateInterval(of: .weekOfYear, for: date)?.start ?? cal.startOfDay(for: date) }
        var weekStarts: [Date] = []
        var cursor = weekStart(start)
        while cursor <= now {
            weekStarts.append(cursor)
            cursor = cal.date(byAdding: .weekOfYear, value: 1, to: cursor) ?? now.addingTimeInterval(1)
        }
        var buckets = Dictionary(uniqueKeysWithValues: weekStarts.map { ($0, Week(start: $0)) })
        for workout in workouts {
            guard buckets[workout.week] != nil else { continue }
            buckets[workout.week]?.volumeKg += workout.volumeKg
            buckets[workout.week]?.sets += workout.sets
            buckets[workout.week]?.workouts += 1
        }
        self.weeks = weekStarts.compactMap { buckets[$0] }

        // Streak: consecutive weeks with a workout. This week only counts once it has one.
        let trained = Set(workouts.map(\.week))
        var streakCursor = weekStart(now)
        if !trained.contains(streakCursor) {
            streakCursor = cal.date(byAdding: .weekOfYear, value: -1, to: streakCursor) ?? streakCursor
        }
        var streak = 0
        while trained.contains(streakCursor) {
            streak += 1
            guard let previousWeek = cal.date(byAdding: .weekOfYear, value: -1, to: streakCursor) else { break }
            streakCursor = previousWeek
        }
        self.streakWeeks = streak

        // Weekly sets per muscle, and when each was last trained.
        var load: [MuscleGroup: Double] = [:]
        for workout in inRange {
            load.merge(workout.muscleSets, uniquingKeysWith: +)
        }
        let lastTrained = log.lastTrained
        let weekCount = Double(range.weeks)
        let muscles: [MuscleLoad] = lastTrained.keys
            .map { group -> MuscleLoad in
                let sets: Double = load[group] ?? 0
                return MuscleLoad(group: group, weeklySets: sets / weekCount, lastTrained: lastTrained[group])
            }
            .sorted { (a: MuscleLoad, b: MuscleLoad) -> Bool in
                if a.weeklySets != b.weeklySets { return a.weeklySets > b.weeklySets }
                return a.group.rawValue < b.group.rawValue
            }
        self.muscles = muscles

        // Records set within the range, newest first.
        self.records = lifts
            .flatMap { lift in lift.sessions.filter { $0.isRecord && $0.date >= start }.map { Record(lift: lift, session: $0) } }
            .sorted { $0.session.date > $1.session.date }

        // Trends: compare the start of the range with its end (best of two sessions each, to damp noise).
        var improving: [Trend] = []
        var stalled: [Trend] = []
        for lift in lifts {
            let recent = lift.sessions.filter { $0.date >= start }
            if recent.count >= 3 {
                let first = max(recent[0].metric, recent[1].metric)
                let last = max(recent[recent.count - 1].metric, recent[recent.count - 2].metric)
                if first > 0, last / first - 1 > 0.005 {
                    improving.append(Trend(lift: lift, points: recent.map(\.metric), change: last / first - 1))
                }
            }
            if lift.sessionsSinceBest >= 4, let lastDate = lift.sessions.last?.date, now.timeIntervalSince(lastDate) < 21 * 86400 {
                stalled.append(Trend(lift: lift, points: lift.sessions.suffix(8).map(\.metric), change: 0))
            }
        }
        self.improving = Array(improving.sorted { $0.change > $1.change }.prefix(5))
        self.stalled = Array(stalled.sorted { $0.lift.sessionsSinceBest > $1.lift.sessionsSinceBest }.prefix(5))

        self.insights = Self.insights(
            range: range, now: now, improving: self.improving, stalled: self.stalled, muscles: muscles,
            perWeek: workoutsPerWeek, previousPerWeek: previousWorkoutsPerWeek
        )
    }

    // MARK: Insights

    private static func insights(
        range: ProgressRange, now: Date, improving: [Trend], stalled: [Trend], muscles: [MuscleLoad],
        perWeek: Double, previousPerWeek: Double
    ) -> [Insight] {
        var result: [Insight] = []
        func add(_ symbol: String, _ title: String, _ detail: String, _ tone: Insight.Tone, _ route: Route? = nil) {
            result.append(Insight(id: result.count, symbol: symbol, title: title, detail: detail, tone: tone, route: route))
        }

        // Only name the variant when the exercise has more than one.
        func variantNote(_ lift: LiftHistory, _ wrap: (String) -> String) -> String {
            guard let variant = lift.variant, lift.exercise.sortedVariants.count > 1 else { return "" }
            return wrap(variant.name.lowercased())
        }

        // Prefer a weighted lift: a percentage of reps isn't comparable to one of load.
        if let top = improving.first(where: \.lift.usesWeight) ?? improving.first {
            let what = top.lift.usesWeight ? "Estimated max" : "Best set"
            let variant = variantNote(top.lift) { " with the \($0) variant" }
            add("arrow.up.right", "\(top.lift.exercise.name) is climbing",
                "\(what) up \(Fmt.percent(top.change, signed: false))\(variant) over the last \(range.phrase).",
                .good, .exercise(top.lift.exercise, top.lift.variant))
        }

        if let stall = stalled.first {
            let sessions = stall.lift.sessionsSinceBest
            add("pause", "\(stall.lift.exercise.name) has stalled",
                "No new best in \(sessions) sessions\(variantNote(stall.lift) { " (\($0))" }). A new rep range or a lighter week can restart progress.",
                .attention, .exercise(stall.lift.exercise, stall.lift.variant))
        }

        let cal = Calendar.current
        if let overdue = muscles
            .compactMap({ muscle -> (MuscleLoad, Int)? in
                guard let last = muscle.lastTrained else { return nil }
                let days = cal.dateComponents([.day], from: cal.startOfDay(for: last), to: cal.startOfDay(for: now)).day ?? 0
                return days >= 10 ? (muscle, days) : nil
            })
            .max(by: { $0.1 < $1.1 }) {
            add("clock", "Time to train \(overdue.0.group.name.lowercased())", "Last trained \(overdue.1) days ago.", .attention)
        }

        let push = muscles.filter { [.chest, .shoulders, .triceps].contains($0.group) }.reduce(0) { $0 + $1.weeklySets }
        let pull = muscles.filter { [.back, .biceps].contains($0.group) }.reduce(0) { $0 + $1.weeklySets }
        if push > 0, pull > 0 {
            let ratio = push / pull
            if ratio >= 1.5 {
                add("scalemass", "More pushing than pulling",
                    "\(ratio.formatted(.number.precision(.fractionLength(1))))× as many sets for chest, shoulders and triceps as for back and biceps. More rows and pull-downs would even it out.",
                    .attention)
            } else if ratio <= 1 / 1.5 {
                add("scalemass", "More pulling than pushing",
                    "\((1 / ratio).formatted(.number.precision(.fractionLength(1))))× as many sets for back and biceps as for chest, shoulders and triceps.",
                    .neutral)
            }
        }

        if previousPerWeek > 0, abs(perWeek - previousPerWeek) >= 0.3 {
            let more = perWeek > previousPerWeek
            add(more ? "calendar.badge.plus" : "calendar.badge.minus",
                more ? "Training more often" : "Training less often",
                "\(Fmt.decimal(perWeek)) workouts a week, \(more ? "up" : "down") from \(Fmt.decimal(previousPerWeek)) in the \(range.phrase) before.",
                more ? .good : .neutral)
        }

        return Array(result.prefix(4))
    }
}

extension Fmt {
    /// "+12%", "−3%", "+0.8%"
    static func percent(_ fraction: Double, signed: Bool = true) -> String {
        let value = abs(fraction * 100)
        let digits = value < 1 ? 1 : 0
        let sign = signed ? (fraction >= 0 ? "+" : "−") : ""
        return "\(sign)\(value.formatted(.number.precision(.fractionLength(digits))))%"
    }

    static func decimal(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)))
    }
}
