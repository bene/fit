//
//  ProgressReport.swift
//  fit
//
//  Turns the training log into progress: records, trends, stalls, muscle balance and
//  training consistency. Shared with the widgets, so it works on plain values only.
//

import Foundation

// MARK: - Range

enum ProgressRange: String, CaseIterable, Identifiable, Codable, Sendable {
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

// MARK: - Training log

/// The training history as plain values: everything the progress report needs. The app builds
/// it from the store and saves a copy for the widgets, so nothing here touches SwiftData.
struct TrainingLog: Codable {
    struct Entry: Codable {
        let start: Date
        /// Start of the calendar week the workout began in.
        let week: Date
        let sets: Int
        let volumeKg: Double
        /// Primary muscle counts a full set, secondary muscles half a set.
        let muscleSets: [MuscleGroup: Double]
    }

    /// Every session of one exercise + variant, oldest first.
    struct Lift: Codable, Identifiable {
        /// Stable across launches, so a widget can link to the exercise.
        let id: String
        let exerciseName: String
        let variantName: String?
        /// The exercise has more than one variant, so the variant is worth naming.
        let hasOtherVariants: Bool
        let primaryGroup: MuscleGroup?
        /// Bodyweight equipment: sets read "12 reps" or "+10 kg × 8".
        let isBodyweight: Bool
        /// False for lifts only ever done at bodyweight: progress is then measured in reps.
        let usesWeight: Bool
        let sessions: [Session]
        /// The first session that reached the all-time best.
        let bestIndex: Int?

        /// "Bench press (barbell)"
        var name: String {
            guard let variantName else { return exerciseName }
            return "\(exerciseName) (\(variantName.lowercased()))"
        }

        var bestSession: Session? { bestIndex.map { sessions[$0] } }
        var sessionsSinceBest: Int { bestIndex.map { sessions.count - 1 - $0 } ?? 0 }

        /// "85 kg × 5" for a session's best set.
        func topSet(_ session: Session, _ unit: WeightUnit) -> String {
            Fmt.set(weightKg: session.topWeightKg, reps: session.topReps, bodyweight: isBodyweight, unit)
        }
    }

    struct Session: Codable {
        let date: Date
        /// Estimated 1 rep max in kg, or best reps for bodyweight-only lifts.
        let metric: Double
        /// The best metric before this session; nil for the first session.
        let previousBest: Double?
        /// The session's best set.
        let topWeightKg: Double
        let topReps: Int

        var isRecord: Bool { previousBest.map { metric > $0 + 0.001 } ?? false }
    }

    /// Workouts with at least one set, oldest first.
    var workouts: [Entry]
    var lifts: [Lift]
    var lastTrained: [MuscleGroup: Date]

    static let empty = TrainingLog(workouts: [], lifts: [], lastTrained: [:])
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
        let lift: TrainingLog.Lift
        let session: TrainingLog.Session
        var id: String { "\(lift.id)@\(session.date.timeIntervalSinceReferenceDate)" }
        var gain: Double { session.metric - (session.previousBest ?? session.metric) }
    }

    struct Trend: Identifiable {
        let lift: TrainingLog.Lift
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
        /// The lift it's about, if any: tapping it opens that exercise.
        var liftID: String? = nil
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
        func add(_ symbol: String, _ title: String, _ detail: String, _ tone: Insight.Tone, _ liftID: String? = nil) {
            result.append(Insight(id: result.count, symbol: symbol, title: title, detail: detail, tone: tone, liftID: liftID))
        }

        // Only name the variant when the exercise has more than one.
        func variantNote(_ lift: TrainingLog.Lift, _ wrap: (String) -> String) -> String {
            guard let variant = lift.variantName, lift.hasOtherVariants else { return "" }
            return wrap(variant.lowercased())
        }

        // Prefer a weighted lift: a percentage of reps isn't comparable to one of load.
        if let top = improving.first(where: \.lift.usesWeight) ?? improving.first {
            let what = top.lift.usesWeight ? "Estimated max" : "Best set"
            let variant = variantNote(top.lift) { " with the \($0) variant" }
            add("arrow.up.right", "\(top.lift.exerciseName) is climbing",
                "\(what) up \(Fmt.percent(top.change, signed: false))\(variant) over the last \(range.phrase).",
                .good, top.lift.id)
        }

        if let stall = stalled.first {
            let sessions = stall.lift.sessionsSinceBest
            add("pause", "\(stall.lift.exerciseName) has stalled",
                "No new best in \(sessions) sessions\(variantNote(stall.lift) { " (\($0))" }). A new rep range or a lighter week can restart progress.",
                .attention, stall.lift.id)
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

extension ProgressReport {
    /// One row per lift: its latest record, and how many it set in the period. Newest first.
    var recordsByLift: [(record: Record, count: Int)] {
        var order: [String] = []
        var latest: [String: Record] = [:]
        var counts: [String: Int] = [:]
        for record in records { // newest first
            let key = record.lift.id
            if latest[key] == nil { latest[key] = record; order.append(key) }
            counts[key, default: 0] += 1
        }
        return order.compactMap { key in latest[key].map { (record: $0, count: counts[key] ?? 1) } }
    }
}

extension ProgressReport.MuscleLoad {
    /// Whole days since the muscle was last trained, or nil if never.
    func daysSinceTrained(now: Date = .now) -> Int? {
        guard let lastTrained else { return nil }
        let cal = Calendar.current
        return cal.dateComponents([.day], from: cal.startOfDay(for: lastTrained), to: cal.startOfDay(for: now)).day
    }

    /// Ten days or more without training it.
    func isOverdue(now: Date = .now) -> Bool { (daysSinceTrained(now: now) ?? 0) >= 10 }
}
