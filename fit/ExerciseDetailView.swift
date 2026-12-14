//
//  ExerciseDetailView.swift
//  fit
//

import SwiftUI
import SwiftData
import Charts

struct ExerciseDetailView: View {
    let exercise: Exercise

    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .kg
    @State private var variant: ExerciseVariant?
    @State private var showEditor = false

    init(exercise: Exercise, variant: ExerciseVariant? = nil) {
        self.exercise = exercise
        _variant = State(initialValue: variant ?? History.defaultVariant(for: exercise))
    }

    var body: some View {
        Group {
            if exercise.isDeleted || exercise.modelContext == nil {
                ContentUnavailableView("Exercise deleted", systemImage: "trash")
            } else {
                content
            }
        }
        .screenBackground()
        .inlineNavigationTitle()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Edit") { showEditor = true }
            }
        }
        .sheet(isPresented: $showEditor) {
            ExerciseEditorView(exercise: exercise, onDelete: { dismiss() })
        }
    }

    private var content: some View {
        let sessions = History.sessions(of: exercise, variant: variant)
        let lift = LiftHistory(
            exercise: exercise,
            variant: variant,
            sets: exercise.allSets.filter { $0.variant?.persistentModelID == variant?.persistentModelID }
        )
        let hasLooseSets = !exercise.sortedVariants.isEmpty && exercise.allSets.contains { $0.variant == nil }
        let color = exercise.primaryGroup?.color ?? Theme.ink

        return ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header

                if !exercise.sortedVariants.isEmpty {
                    variantChips(includeNone: hasLooseSets)
                }

                if sessions.isEmpty {
                    Text("No sets logged for \(variant?.name.lowercased() ?? "this exercise") yet. Log one to start the trend line.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSoft)
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
                } else {
                    LiftStats(lift: lift, unit: unit)
                    LiftChart(lift: lift, unit: unit, color: color)
                        .id(lift.id)
                    if lift.usesWeight {
                        RepMaxesCard(sets: lift.sessions.flatMap(\.sets), unit: unit)
                    }
                    historyList(sessions)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom) {
            NavigationLink(value: Route.log(exercise, variant)) {
                Label(variant.map { "Log \($0.name.lowercased())" } ?? "Log a set", systemImage: "plus")
            }
            .buttonStyle(.plate)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(exercise.name)
                .font(.stamp(.largeTitle))
                .foregroundStyle(Theme.ink)
            if !exercise.muscleGroups.isEmpty {
                FlowLayout(spacing: 6, lineSpacing: 6) {
                    ForEach(exercise.muscleGroups) { MuscleTag(group: $0) }
                }
            }
            if !exercise.notes.isEmpty {
                Text(exercise.notes)
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
                    .padding(.top, 2)
            }
        }
        .padding(.top, 4)
    }

    private func variantChips(includeNone: Bool) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(exercise.sortedVariants) { item in
                    chip(item.name, symbol: item.equipment.symbol, selected: item == variant) { variant = item }
                }
                if includeNone {
                    chip("No variant", symbol: "circle.dashed", selected: variant == nil) { variant = nil }
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(.horizontal, -20)
    }

    private func chip(_ title: String, symbol: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy, action)
        } label: {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(selected ? Theme.ground : Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(selected ? Theme.ink : Theme.surface, in: .capsule)
                .overlay(Capsule().strokeBorder(selected ? .clear : Theme.line))
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func historyList(_ sessions: [Session]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Sessions")
            VStack(spacing: 0) {
                ForEach(Array(sessions.enumerated()), id: \.element.id) { index, session in
                    NavigationLink(value: Route.workout(session.workout)) {
                        SessionRow(session: session, unit: unit)
                    }
                    .buttonStyle(.plain)
                    if index < sessions.count - 1 {
                        Divider().overlay(Theme.line).padding(.leading, 76)
                    }
                }
            }
            .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
        }
    }
}

// MARK: - Stats

struct LiftStats: View {
    let lift: LiftHistory
    let unit: WeightUnit

    private struct Item: Identifiable {
        let label: String
        let value: String
        let caption: String?
        var tone: Color = Theme.ink
        var id: String { label }
    }

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 16, alignment: .leading), GridItem(.flexible(), alignment: .leading)],
                  alignment: .leading, spacing: 18) {
            ForEach(items) { item in
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.value)
                        .font(.stamp(.headline, .heavy))
                        .foregroundStyle(item.tone)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(item.label)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.inkSoft)
                    if let caption = item.caption {
                        Text(caption)
                            .font(.caption2)
                            .foregroundStyle(Theme.inkSoft.opacity(0.85))
                            .lineLimit(2)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(16)
        .background(Theme.surface, in: .rect(cornerRadius: 22, style: .continuous))
    }

    private var items: [Item] {
        var items: [Item] = []
        let sessions = lift.sessions
        guard let best = lift.bestSession else { return items }

        items.append(Item(label: "Best set", value: Fmt.set(best.top, unit), caption: Fmt.daysAgo(best.date)))
        if lift.usesWeight {
            items.append(Item(label: "Est. 1 rep max", value: Fmt.weightWithUnit(best.metric.rounded(), unit),
                              caption: "Estimated from your best set"))
        }

        let since = Calendar.current.date(byAdding: .day, value: -90, to: .now) ?? .distantPast
        if let rate = lift.monthlyRate(since: since) {
            let display = lift.usesWeight ? unit.fromKg(rate) : rate
            let rounded = (display * 10).rounded() / 10
            let amount = lift.usesWeight ? "\(Fmt.number(abs(rounded))) \(unit.label)" : "\(Fmt.number(abs(rounded))) reps"
            items.append(Item(label: "Per month", value: "\(rounded >= 0 ? "+" : "−")\(amount)",
                              caption: "Trend over the last 90 days",
                              tone: rounded > 0 ? Theme.up : rounded < 0 ? Theme.down : Theme.ink))
        } else {
            items.append(Item(label: "Per month", value: "–", caption: "Needs 3 sessions across 2 weeks"))
        }

        let records = sessions.filter(\.isRecord).count
        let sinceBest = lift.sessionsSinceBest
        items.append(Item(label: records == 1 ? "Record" : "Records", value: "\(records)",
                          caption: sinceBest == 0 ? "Latest session was a best" : "\(sinceBest) \(sinceBest == 1 ? "session" : "sessions") since the last",
                          tone: sinceBest >= 4 ? Theme.caution : Theme.ink))

        let totalSets = sessions.reduce(0) { $0 + $1.sets.count }
        items.append(Item(label: "Sessions", value: "\(sessions.count)", caption: "\(totalSets) sets in total"))

        // Compare finished sessions only: a workout in progress would always look smaller.
        let completed = sessions.filter { !WorkoutGrouping.isActive($0.workout) }
        if completed.count >= 2 {
            let latest = completed[completed.count - 1], previous = completed[completed.count - 2]
            let current = lift.usesWeight ? latest.volumeKg : Double(latest.totalReps)
            let before = lift.usesWeight ? previous.volumeKg : Double(previous.totalReps)
            let change = before > 0 ? current / before - 1 : 0
            items.append(Item(label: lift.usesWeight ? "Last finished session" : "Last finished session, reps",
                              value: lift.usesWeight ? Fmt.volume(current, unit) : "\(Int(current))",
                              caption: abs(change) < 0.005 ? "Same as the session before" : "\(Fmt.percent(change)) on the session before"))
        }
        return items
    }
}

// MARK: - Chart

struct LiftChart: View {
    let lift: LiftHistory
    let unit: WeightUnit
    let color: Color

    enum Metric: String, CaseIterable, Identifiable {
        case estMax, heaviest, volume, bestReps, totalReps
        var id: String { rawValue }

        static func options(usesWeight: Bool) -> [Metric] {
            usesWeight ? [.estMax, .heaviest, .volume] : [.bestReps, .totalReps]
        }

        var short: String {
            switch self {
            case .estMax: "Est. max"
            case .heaviest: "Heaviest"
            case .volume: "Volume"
            case .bestReps: "Best set"
            case .totalReps: "Total reps"
            }
        }

        var title: String {
            switch self {
            case .estMax: "Estimated 1 rep max"
            case .heaviest: "Heaviest weight lifted"
            case .volume: "Volume per session"
            case .bestReps: "Most reps in a set"
            case .totalReps: "Total reps per session"
            }
        }

        /// Records are defined on these metrics, so new bests are marked on them.
        var marksRecords: Bool { self == .estMax || self == .bestReps }
    }

    private struct Point: Identifiable {
        let session: LiftSession
        let value: Double
        var id: PersistentIdentifier { session.id }
        var date: Date { session.date }
    }

    @State private var metric: Metric?
    @State private var selectedDate: Date?

    var body: some View {
        let options = Metric.options(usesWeight: lift.usesWeight)
        let metric = self.metric ?? options[0]
        let points = lift.sessions.map { Point(session: $0, value: value(of: $0, metric)) }
        let selected = selectedDate.flatMap { date in
            points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
        }
        let showRecords = metric.marksRecords && points.contains { $0.session.isRecord }

        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(metric.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Text(trendLine(points.map(\.value), metric: metric))
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
            }

            PillPicker(selection: Binding(get: { metric }, set: { self.metric = $0 }), options: options) { $0.short }

            if points.count < 2 {
                Text("Log a second session to see your trend.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                Chart {
                    ForEach(points) { point in
                        LineMark(x: .value("Date", point.date), y: .value(metric.short, point.value))
                            .foregroundStyle(color)
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                            .interpolationMethod(.monotone)
                        let isRecord = metric.marksRecords && point.session.isRecord
                        PointMark(x: .value("Date", point.date), y: .value(metric.short, point.value))
                            .foregroundStyle(isRecord ? Theme.plateYellow : color)
                            .symbolSize(selected?.id == point.id ? 140 : isRecord ? 70 : 36)
                    }
                    if let selected {
                        RuleMark(x: .value("Date", selected.date))
                            .foregroundStyle(Theme.inkFaint)
                            .lineStyle(StrokeStyle(lineWidth: 1))
                            .annotation(position: .top, spacing: 6, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                                tooltip(selected, metric: metric)
                            }
                    }
                }
                .chartXSelection(value: $selectedDate)
                .chartYScale(domain: .automatic(includesZero: false))
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                        AxisGridLine().foregroundStyle(Theme.line)
                        AxisValueLabel {
                            if let number = value.as(Double.self) {
                                Text(number.formatted(.number.notation(.compactName)))
                                    .foregroundStyle(Theme.inkSoft)
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) {
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated)).foregroundStyle(Theme.inkSoft)
                    }
                }
                .frame(height: 200)
                .padding(.top, 18)
                .sensoryFeedback(.selection, trigger: selected?.id)
                .animation(.snappy, value: metric)

                if showRecords {
                    HStack(spacing: 5) {
                        Circle().fill(Theme.plateYellow).frame(width: 9, height: 9)
                        Text("New best")
                    }
                    .font(.caption)
                    .foregroundStyle(Theme.inkSoft)
                }
            }
        }
        .padding(16)
        .background(Theme.surface, in: .rect(cornerRadius: 22, style: .continuous))
    }

    private func value(of session: LiftSession, _ metric: Metric) -> Double {
        switch metric {
        case .estMax: unit.fromKg(session.metric)
        case .heaviest: unit.fromKg(session.heaviestKg)
        case .volume: unit.fromKg(session.volumeKg)
        case .bestReps: Double(session.sets.map(\.reps).max() ?? 0)
        case .totalReps: Double(session.totalReps)
        }
    }

    private func formatted(_ value: Double, _ metric: Metric) -> String {
        switch metric {
        case .estMax, .heaviest: "\(Fmt.number((value * 10).rounded() / 10)) \(unit.label)"
        case .volume: Fmt.volume(unit.toKg(value), unit)
        case .bestReps, .totalReps: "\(Int(value)) reps"
        }
    }

    private func tooltip(_ point: Point, metric: Metric) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(point.date.formatted(.dateTime.day().month(.abbreviated).year()))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
            Text(formatted(point.value, metric))
                .font(.footnote.weight(.bold).monospacedDigit())
            Text("Top set \(Fmt.set(point.session.top, unit))")
                .font(.caption2.monospacedDigit())
            if metric.marksRecords, point.session.isRecord {
                Label("New best", systemImage: "trophy.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Theme.caution)
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Theme.surface, in: .rect(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
    }

    private func trendLine(_ values: [Double], metric: Metric) -> String {
        guard let first = values.first, let last = values.last, values.count > 1 else {
            return "One point per session"
        }
        let change = last - first
        if abs(change) < 0.5 { return "Holding steady over \(values.count) sessions" }
        return "\(change > 0 ? "Up" : "Down") \(formatted(abs(change), metric)) over \(values.count) sessions"
    }
}

// MARK: - Rep maxes

/// The heaviest weight lifted for each rep count. Rep counts beaten by a heavier set
/// with more reps are dropped, so the list reads as a strength curve.
struct RepMaxesCard: View {
    let sets: [SetEntry]
    let unit: WeightUnit

    private var entries: [(reps: Int, set: SetEntry)] {
        var best: [Int: SetEntry] = [:]
        for set in sets where set.weightKg > 0 && (1...20).contains(set.reps) {
            if let current = best[set.reps], current.weightKg >= set.weightKg { continue }
            best[set.reps] = set
        }
        let sorted = best.sorted { $0.key < $1.key }
        return sorted
            .filter { reps, set in !sorted.contains { $0.key > reps && $0.value.weightKg >= set.weightKg } }
            .map { (reps: $0.key, set: $0.value) }
    }

    var body: some View {
        let entries = entries
        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    SectionTitle(title: "Rep maxes")
                    Text("Your heaviest weight for each rep count. A rep count you've beaten with more weight for more reps is left out.")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(entries, id: \.reps) { entry in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(entry.reps) \(entry.reps == 1 ? "rep" : "reps")")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.inkSoft)
                            Text(Fmt.weightWithUnit(entry.set.weightKg, unit))
                                .font(.stamp(.subheadline, .heavy))
                                .foregroundStyle(Theme.ink)
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text(entry.set.timestamp.formatted(.dateTime.day().month(.abbreviated)))
                                .font(.caption2)
                                .foregroundStyle(Theme.inkSoft)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Theme.surface, in: .rect(cornerRadius: 14, style: .continuous))
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }
}

// MARK: - Session row

struct SessionRow: View {
    let session: Session
    let unit: WeightUnit

    var body: some View {
        let top = session.topSet
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                Text(session.date.formatted(.dateTime.day()))
                    .font(.stamp(.title2, .black))
                    .foregroundStyle(Theme.ink)
                Text(session.date.formatted(.dateTime.month(.abbreviated)))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
            }
            .frame(width: 46)

            VStack(alignment: .leading, spacing: 8) {
                Text("\(session.workout.title), \(Fmt.daysAgo(session.date).lowercased())")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                FlowLayout(spacing: 6, lineSpacing: 6) {
                    ForEach(session.sets) { set in
                        let isTop = set == top
                        Text(Fmt.set(set, unit))
                            .font(.subheadline.weight(isTop ? .bold : .medium).monospacedDigit())
                            .foregroundStyle(Theme.ink.opacity(isTop ? 1 : 0.75))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(isTop ? Theme.plateYellow.opacity(0.3) : Theme.ground, in: .rect(cornerRadius: 8, style: .continuous))
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .contentShape(.rect)
    }
}

#Preview {
    NavigationStack {
        ExerciseDetailView(exercise: try! DemoData.previewContainer.mainContext.fetch(FetchDescriptor<Exercise>()).first { $0.name == "Bench press" }!)
    }
    .modelContainer(DemoData.previewContainer)
}
