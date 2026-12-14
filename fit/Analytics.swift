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

/// One exercise + variant in one workout.
struct LiftSession: Identifiable {
    let workout: Workout
    let sets: [SetEntry]
    let top: SetEntry
    /// Estimated 1 rep max in kg, or best reps for bodyweight-only lifts.
    let metric: Double
    /// The best metric before this session; nil for the first session.
    let previousBest: Double?

    var id: PersistentIdentifier { workout.persistentModelID }
    var date: Date { sets.first?.timestamp ?? workout.startedAt }
    var isRecord: Bool { previousBest.map { metric > $0 + 0.001 } ?? false }
    var heaviestKg: Double { sets.map(\.weightKg).max() ?? 0 }
    var volumeKg: Double { sets.reduce(0) { $0 + $1.volumeKg } }
    var totalReps: Int { sets.reduce(0) { $0 + $1.reps } }
}

/// Every session of one exercise + variant, oldest first, with records marked.
struct LiftHistory: Identifiable {
    let exercise: Exercise
    let variant: ExerciseVariant?
    /// False for lifts only ever done at bodyweight: progress is then measured in reps.
    let usesWeight: Bool
    let sessions: [LiftSession]

    var id: String { ExerciseBlock.key(exercise, variant) }

    /// "Bench press (barbell)"
    var name: String {
        guard let variant else { return exercise.name }
        return "\(exercise.name) (\(variant.name.lowercased()))"
    }

    init(exercise: Exercise, variant: ExerciseVariant?, sets: [SetEntry]) {
        self.exercise = exercise
        self.variant = variant
        let live = sets.filter { !$0.isDeleted && $0.workout != nil }
        let usesWeight = live.contains { $0.weightKg > 0 }
        self.usesWeight = usesWeight

        let grouped = Dictionary(grouping: live) { $0.workout!.persistentModelID }
        let ordered = grouped.values
            .map { $0.sorted { $0.timestamp < $1.timestamp } }
            .sorted { ($0.first?.timestamp ?? .distantPast) < ($1.first?.timestamp ?? .distantPast) }

        var best: Double?
        var result: [LiftSession] = []
        for sets in ordered {
            guard let workout = sets.first?.workout,
                  let top = sets.max(by: { Self.metric($0, usesWeight) < Self.metric($1, usesWeight) }) else { continue }
            let metric = Self.metric(top, usesWeight)
            result.append(LiftSession(workout: workout, sets: sets, top: top, metric: metric, previousBest: best))
            best = max(best ?? metric, metric)
        }
        self.sessions = result
    }

    static func metric(_ set: SetEntry, _ usesWeight: Bool) -> Double {
        usesWeight ? set.estimatedOneRepMax : Double(set.reps)
    }

    /// The first session that reached the all-time best.
    var bestSession: LiftSession? { sessions.max { $0.metric < $1.metric } }

    var sessionsSinceBest: Int {
        guard let best = bestSession, let index = sessions.firstIndex(where: { $0.id == best.id }) else { return 0 }
        return sessions.count - 1 - index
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

    /// Histories for every lift that appears in these workouts.
    static func all(from workouts: [Workout]) -> [LiftHistory] {
        var buckets: [String: (Exercise, ExerciseVariant?, [SetEntry])] = [:]
        for workout in workouts {
            for set in workout.sortedSets {
                guard let exercise = set.exercise else { continue }
                let key = ExerciseBlock.key(exercise, set.variant)
                buckets[key, default: (exercise, set.variant, [])].2.append(set)
            }
        }
        return buckets.values.map { LiftHistory(exercise: $0.0, variant: $0.1, sets: $0.2) }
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

    init(workouts allWorkouts: [Workout], range: ProgressRange, now: Date = .now) {
        let cal = Calendar.current
        let workouts = allWorkouts
            .filter { !$0.isDeleted && !$0.sortedSets.isEmpty }
            .sorted { $0.startedAt < $1.startedAt }
        let span = TimeInterval(range.weeks * 7 * 86400)
        let start = now.addingTimeInterval(-span)
        let previousStart = start.addingTimeInterval(-span)
        let inRange = workouts.filter { $0.startedAt >= start }
        let inPrevious = workouts.filter { $0.startedAt >= previousStart && $0.startedAt < start }
        let lifts = LiftHistory.all(from: workouts)

        self.range = range
        self.start = start
        self.hasAnyData = !workouts.isEmpty

        // Totals, current vs the equally long period before.
        func totals(_ list: [Workout], from: Date, to: Date) -> Totals {
            var result = Totals()
            result.workouts = list.count
            result.sets = list.reduce(0) { $0 + $1.sortedSets.count }
            result.volumeKg = list.reduce(0) { $0 + $1.totalVolumeKg }
            result.records = lifts.reduce(0) { count, lift in
                count + lift.sessions.filter { $0.isRecord && $0.date >= from && $0.date < to }.count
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
            let key = weekStart(workout.startedAt)
            guard buckets[key] != nil else { continue }
            buckets[key]?.volumeKg += workout.totalVolumeKg
            buckets[key]?.sets += workout.sortedSets.count
            buckets[key]?.workouts += 1
        }
        self.weeks = weekStarts.compactMap { buckets[$0] }

        // Streak: consecutive weeks with a workout. This week only counts once it has one.
        let trained = Set(workouts.map { weekStart($0.startedAt) })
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
        var lastTrained: [MuscleGroup: Date] = [:]
        for workout in workouts {
            for set in workout.sortedSets {
                guard let groups = set.exercise?.muscleGroups else { continue }
                for (index, group) in groups.enumerated() {
                    if workout.startedAt >= start { load[group, default: 0] += index == 0 ? 1 : 0.5 }
                    lastTrained[group] = max(lastTrained[group] ?? .distantPast, set.timestamp)
                }
            }
        }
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
