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

    init(exercise: Exercise) {
        self.exercise = exercise
        _variant = State(initialValue: History.defaultVariant(for: exercise))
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
        let hasLooseSets = !exercise.sortedVariants.isEmpty && exercise.allSets.contains { $0.variant == nil }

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
                    stats(sessions)
                    ProgressChart(sessions: sessions, unit: unit, color: exercise.primaryGroup?.color ?? Theme.ink)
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

    private func stats(_ sessions: [Session]) -> some View {
        let best = sessions.flatMap(\.sets).max { $0.estimatedOneRepMax < $1.estimatedOneRepMax }
        let totalSets = sessions.reduce(0) { $0 + $1.sets.count }
        return HStack(alignment: .top, spacing: 0) {
            stat(best.map { Fmt.set($0, unit) } ?? "–", "Best set")
            if let best, best.weightKg > 0 {
                stat(Fmt.weightWithUnit(best.estimatedOneRepMax.rounded(), unit), "Est. 1 rep max")
            }
            stat("\(sessions.count)", sessions.count == 1 ? "Session" : "Sessions", detail: "\(totalSets) sets")
        }
    }

    private func stat(_ value: String, _ label: String, detail: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.stamp(.headline, .heavy))
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(detail.map { "\(label), \($0)" } ?? label)
                .font(.caption)
                .foregroundStyle(Theme.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

// MARK: - Chart

struct ProgressChart: View {
    let sessions: [Session]
    let unit: WeightUnit
    let color: Color

    @State private var selectedDate: Date?

    private struct Point: Identifiable {
        let date: Date
        let value: Double
        let set: SetEntry
        var id: Date { date }
    }

    var body: some View {
        let usesWeight = sessions.contains { $0.sets.contains { $0.weightKg > 0 } }
        let points: [Point] = sessions.reversed().compactMap { session in
            guard let top = usesWeight ? session.topSet : session.sets.max(by: { $0.reps < $1.reps }) else { return nil }
            let value = usesWeight ? unit.fromKg(top.estimatedOneRepMax) : Double(top.reps)
            return Point(date: session.date, value: value, set: top)
        }
        let selected = selectedDate.flatMap { date in
            points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
        }

        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(usesWeight ? "Estimated 1 rep max" : "Most reps in a set")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Text(trendLine(points.map(\.value), usesWeight: usesWeight))
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
            }

            if points.count < 2 {
                Text("Log a second session to see your trend.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                Chart {
                    ForEach(points) { point in
                        LineMark(x: .value("Date", point.date), y: .value("Value", point.value))
                            .foregroundStyle(color)
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                            .interpolationMethod(.monotone)
                        PointMark(x: .value("Date", point.date), y: .value("Value", point.value))
                            .foregroundStyle(color)
                            .symbolSize(selected?.id == point.id ? 120 : 50)
                    }
                    if let selected {
                        RuleMark(x: .value("Date", selected.date))
                            .foregroundStyle(Theme.inkFaint)
                            .lineStyle(StrokeStyle(lineWidth: 1))
                            .annotation(position: .top, spacing: 6, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(Fmt.set(selected.set, unit))
                                        .font(.footnote.weight(.bold).monospacedDigit())
                                    Text(selected.date.formatted(.dateTime.day().month(.abbreviated)))
                                        .font(.caption2)
                                        .foregroundStyle(Theme.inkSoft)
                                }
                                .foregroundStyle(Theme.ink)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Theme.surface, in: .rect(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
                            }
                    }
                }
                .chartXSelection(value: $selectedDate)
                .chartYScale(domain: .automatic(includesZero: false))
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) {
                        AxisGridLine().foregroundStyle(Theme.line)
                        AxisValueLabel().foregroundStyle(Theme.inkSoft)
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) {
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated)).foregroundStyle(Theme.inkSoft)
                    }
                }
                .frame(height: 190)
                .sensoryFeedback(.selection, trigger: selected?.id)
            }
        }
        .padding(16)
        .background(Theme.surface, in: .rect(cornerRadius: 22, style: .continuous))
    }

    private func trendLine(_ values: [Double], usesWeight: Bool) -> String {
        guard let first = values.first, let last = values.last, values.count > 1 else {
            return usesWeight ? "From your best set each session" : "From each session"
        }
        let change = last - first
        if abs(change) < 0.5 { return "Holding steady over \(values.count) sessions" }
        let amount = usesWeight ? "\(Fmt.number(abs(change).rounded())) \(unit.label)" : "\(Int(abs(change))) reps"
        return "\(change > 0 ? "Up" : "Down") \(amount) over \(values.count) sessions"
    }
}

#Preview {
    NavigationStack {
        ExerciseDetailView(exercise: try! DemoData.previewContainer.mainContext.fetch(FetchDescriptor<Exercise>()).first { $0.name == "Bench press" }!)
    }
    .modelContainer(DemoData.previewContainer)
}
