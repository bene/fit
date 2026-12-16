//
//  ProgressScreen.swift
//  fit
//

import SwiftUI
import SwiftData
import Charts

struct ProgressScreen: View {
    @Query(sort: \Workout.startedAt) private var workouts: [Workout]
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .kg
    @AppStorage("progressRange") private var range: ProgressRange = .weeks12

    @Binding var path: [Route]
    @State private var showAllRecords = false
    @State private var store = ProgressStore()

    var body: some View {
        NavigationStack(path: $path) {
            let report = store.report(for: workouts, range: range)
            ScrollView {
                // Lazy, so a range switch only redraws the sections on screen. Content changes
                // aren't animated as a whole: cross-fading every number on the page is drawn on
                // the CPU and made switching ranges stutter.
                LazyVStack(alignment: .leading, spacing: 30) { content(report) }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 32)
            }
            .screenBackground()
            .appRoutes()
        }
    }

    @ViewBuilder
    private func content(_ report: ProgressReport) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Progress")
                .font(.stamp(.largeTitle))
                .foregroundStyle(Theme.ink)
            Text(report.hasAnyData
                 ? "The last \(range.phrase), compared with the \(range.phrase) before"
                 : "Trends appear here as you log workouts")
                .foregroundStyle(Theme.inkSoft)
        }
        .padding(.top, 8)

        if report.hasAnyData {
            PillPicker(selection: $range, options: ProgressRange.allCases) { $0.short }

            OverviewCard(report: report, unit: unit)

            if !report.insights.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    SectionTitle(title: "Highlights")
                    InsightList(insights: report.insights) { store.route(for: $0.liftID) }
                }
            }

            WeeklyTrainingChart(weeks: report.weeks, unit: unit)

            if !report.muscles.isEmpty {
                MuscleLoadCard(muscles: report.muscles, range: range)
            }

            recordsSection(report)
            trendsSection(report)
        } else {
            emptyState
        }
    }

    // MARK: Records

    @ViewBuilder
    private func recordsSection(_ report: ProgressReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // One row per lift: its latest record, and how many it set in the period.
            let grouped = report.recordsByLift
            SectionTitle(title: "New records", detail: report.records.isEmpty ? nil : "\(report.records.count) across \(grouped.count) \(grouped.count == 1 ? "exercise" : "exercises")")
            if report.records.isEmpty {
                quietNote("No new bests in this period. Records count when a set beats your best estimated max for that exercise and variant.")
            } else {
                let shown = showAllRecords ? grouped : Array(grouped.prefix(5))
                VStack(spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.element.record.id) { index, item in
                        RouteLink(route: store.route(for: item.record.lift.id)) {
                            RecordRow(record: item.record, count: item.count, unit: unit)
                        }
                        if index < shown.count - 1 {
                            Divider().overlay(Theme.line).padding(.leading, 62)
                        }
                    }
                    if grouped.count > 5 {
                        Divider().overlay(Theme.line)
                        Button(showAllRecords ? "Show fewer" : "Show all \(grouped.count)") {
                            withAnimation(.snappy) { showAllRecords.toggle() }
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.tint)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                    }
                }
                .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
            }
        }
    }

    // MARK: Trends

    @ViewBuilder
    private func trendsSection(_ report: ProgressReport) -> some View {
        if !report.improving.isEmpty || !report.stalled.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "Strength trends")
                if !report.improving.isEmpty {
                    trendGroup("Moving up", note: "Change in estimated max from the start of the period to now. Bodyweight lifts use your best set's reps.", trends: report.improving, stalled: false)
                }
                if !report.stalled.isEmpty {
                    trendGroup("Stalled", note: "Still trained, but no new best in 4 or more sessions.", trends: report.stalled, stalled: true)
                        .padding(.top, 8)
                }
            }
        }
    }

    private func trendGroup(_ title: String, note: String, trends: [ProgressReport.Trend], stalled: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.ink)
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
            }
            VStack(spacing: 0) {
                ForEach(Array(trends.enumerated()), id: \.element.id) { index, trend in
                    RouteLink(route: store.route(for: trend.lift.id)) {
                        TrendRow(trend: trend, stalled: stalled, unit: unit)
                    }
                    if index < trends.count - 1 {
                        Divider().overlay(Theme.line).padding(.leading, 34)
                    }
                }
            }
            .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
        }
    }

    // MARK: Empty

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            PlateStripe(groups: [.back, .quads, .chest], height: 10)
                .frame(width: 100)
            Text("Nothing to chart yet")
                .font(.stamp(.title2, .heavy))
                .foregroundStyle(Theme.ink)
            Text("Log a few workouts and this page fills in: weekly volume, sets per muscle, new records, and which lifts are climbing or stuck.")
                .font(.body)
                .foregroundStyle(Theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(22)
        .background(Theme.surface, in: .rect(cornerRadius: 24, style: .continuous))
    }

    private func quietNote(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Theme.inkSoft)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
    }
}

// MARK: - Overview

struct OverviewCard: View {
    let report: ProgressReport
    let unit: WeightUnit

    var body: some View {
        let current = report.current, previous = report.previous
        VStack(alignment: .leading, spacing: 18) {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 20) {
                GridRow {
                    tile("\(current.workouts)", "Workouts",
                         change: Double(current.workouts - previous.workouts), previous: previous.workouts) { "\(Int($0))" }
                    tile("\(current.sets)", "Sets",
                         change: Double(current.sets - previous.sets), previous: previous.sets) { "\(Int($0))" }
                }
                GridRow {
                    tile(Fmt.volume(current.volumeKg, unit), "Lifted",
                         change: current.volumeKg - previous.volumeKg, previous: Int(previous.volumeKg)) { Fmt.volume($0, unit) }
                    tile("\(current.records)", "New records",
                         change: Double(current.records - previous.records), previous: previous.records) { "\(Int($0))" }
                }
            }

            Divider().overlay(Theme.line)

            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "calendar")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 34, height: 34)
                    .background(Theme.plateYellow.opacity(0.3), in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(report.streakWeeks > 0
                         ? "\(report.streakWeeks) \(report.streakWeeks == 1 ? "week" : "weeks") in a row with a workout"
                         : "No workout in the last two weeks")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.ink)
                    Text("\(Fmt.decimal(report.workoutsPerWeek)) workouts a week on average")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                }
            }
        }
        .padding(18)
        .background(Theme.surface, in: .rect(cornerRadius: 22, style: .continuous))
    }

    private func tile(_ value: String, _ label: String, change: Double, previous: Int, format: @escaping (Double) -> String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.stamp(.title2, .heavy))
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
                .animation(.snappy, value: value)
            Text(label)
                .font(.footnote)
                .foregroundStyle(Theme.inkSoft)
            ChangeLabel(change: change, hasPrevious: previous > 0, format: format)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Insights

struct InsightList: View {
    let insights: [ProgressReport.Insight]
    let route: (ProgressReport.Insight) -> Route?

    var body: some View {
        VStack(spacing: 0) {
            ForEach(insights) { insight in
                Group {
                    if let route = route(insight) {
                        NavigationLink(value: route) { row(insight, chevron: true) }
                            .buttonStyle(.plain)
                    } else {
                        row(insight, chevron: false)
                    }
                }
                if insight.id != insights.last?.id {
                    Divider().overlay(Theme.line).padding(.leading, 62)
                }
            }
        }
        .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
    }

    private func row(_ insight: ProgressReport.Insight, chevron: Bool) -> some View {
        let tone: Color = switch insight.tone {
        case .good: Theme.up
        case .attention: Theme.caution
        case .neutral: Theme.ink
        }
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: insight.symbol)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(tone)
                .frame(width: 34, height: 34)
                .background(tone.opacity(0.14), in: .circle)
            VStack(alignment: .leading, spacing: 3) {
                Text(insight.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.ink)
                Text(insight.detail)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.inkFaint)
                    .padding(.top, 10)
            }
        }
        .padding(14)
        .contentShape(.rect)
    }
}

// MARK: - Weekly chart

struct WeeklyTrainingChart: View {
    let weeks: [ProgressReport.Week]
    let unit: WeightUnit

    enum Metric: String, CaseIterable {
        case volume, sets, workouts
        var title: String {
            switch self {
            case .volume: "Volume"
            case .sets: "Sets"
            case .workouts: "Workouts"
            }
        }
    }

    @State private var metric: Metric = .volume
    @State private var selectedDate: Date?

    var body: some View {
        let cal = Calendar.current
        let currentWeek = cal.dateInterval(of: .weekOfYear, for: .now)?.start
        let selected = selectedDate.flatMap { date in
            weeks.last { $0.start <= date }
        }
        let completed = weeks.filter { $0.start != currentWeek }
        let average = completed.isEmpty ? 0 : completed.reduce(0) { $0 + value($1) } / Double(completed.count)

        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Weekly training")
                    .font(.stamp(.title3, .heavy))
                    .foregroundStyle(Theme.ink)
                Text("\(format(average)) a week on average, current week excluded")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
            }

            PillPicker(selection: $metric, options: Metric.allCases) { $0.title }

            Chart {
                ForEach(weeks) { week in
                    let isCurrent = week.start == currentWeek
                    let isSelected = selected?.id == week.id
                    BarMark(
                        x: .value("Week", week.start, unit: .weekOfYear),
                        y: .value(metric.title, value(week))
                    )
                    .foregroundStyle(isCurrent ? Theme.plateYellow : Theme.ink.opacity(selected == nil || isSelected ? 0.85 : 0.3))
                    .cornerRadius(3)
                }
                if average > 0 {
                    RuleMark(y: .value("Average", average))
                        .foregroundStyle(Theme.inkSoft)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                if let selected {
                    RuleMark(x: .value("Week", selected.start, unit: .weekOfYear))
                        .foregroundStyle(.clear)
                        .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                            tooltip(selected, isCurrent: selected.start == currentWeek)
                        }
                }
            }
            .chartXSelection(value: $selectedDate)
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
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                        .foregroundStyle(Theme.inkSoft)
                }
            }
            .frame(height: 190)
            .padding(.top, 18)
            .sensoryFeedback(.selection, trigger: selected?.id)
            .animation(.snappy, value: metric)

            HStack(spacing: 14) {
                legendItem(Theme.ink.opacity(0.85), "Completed weeks")
                legendItem(Theme.plateYellow, "This week so far")
            }
            .font(.caption)
            .foregroundStyle(Theme.inkSoft)
        }
        .padding(16)
        .background(Theme.surface, in: .rect(cornerRadius: 22, style: .continuous))
    }

    private func value(_ week: ProgressReport.Week) -> Double {
        switch metric {
        case .volume: unit.fromKg(week.volumeKg)
        case .sets: Double(week.sets)
        case .workouts: Double(week.workouts)
        }
    }

    private func format(_ value: Double) -> String {
        switch metric {
        case .volume: Fmt.volume(unit.toKg(value), unit)
        case .sets: "\(Fmt.decimal(value)) sets"
        case .workouts: "\(Fmt.decimal(value)) workouts"
        }
    }

    private func legendItem(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10)
            Text(label)
        }
    }

    private func tooltip(_ week: ProgressReport.Week, isCurrent: Bool) -> some View {
        let end = Calendar.current.date(byAdding: .day, value: 6, to: week.start) ?? week.start
        return VStack(alignment: .leading, spacing: 2) {
            Text(isCurrent ? "This week so far" : (week.start..<end).formatted(.interval.day().month(.abbreviated)))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
            Text(Fmt.volume(week.volumeKg, unit))
                .font(.footnote.weight(.bold).monospacedDigit())
            Text("\(week.workouts) \(week.workouts == 1 ? "workout" : "workouts"), \(week.sets) sets")
                .font(.caption2.monospacedDigit())
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Theme.surface, in: .rect(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line))
    }
}

// MARK: - Muscle load

/// Average weekly sets per muscle against the commonly used 10–20 set range.
struct MuscleLoadCard: View {
    let muscles: [ProgressReport.MuscleLoad]
    let range: ProgressRange

    private let bandLow = 10.0
    private let bandHigh = 20.0
    private let nameWidth: CGFloat = 96
    private let valueWidth: CGFloat = 34

    var body: some View {
        let scaleMax = max(24, (muscles.map(\.weeklySets).max() ?? 0) * 1.1)

        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Sets per muscle each week")
                    .font(.stamp(.title3, .heavy))
                    .foregroundStyle(Theme.ink)
                Text("Average over the last \(range.phrase). The main muscle of an exercise counts a full set, others half. The shaded zone marks 10 to 20 sets a week, a range many lifters aim for.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // Scale
            HStack(spacing: 10) {
                Color.clear.frame(width: nameWidth, height: 1)
                GeometryReader { geo in
                    ForEach([0.0, bandLow, bandHigh], id: \.self) { tick in
                        Text("\(Int(tick))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(Theme.inkSoft)
                            .fixedSize()
                            .position(x: geo.size.width * tick / scaleMax, y: 6)
                    }
                }
                .frame(height: 12)
                Color.clear.frame(width: valueWidth, height: 1)
            }

            VStack(spacing: 12) {
                ForEach(muscles) { muscle in
                    row(muscle, scaleMax: scaleMax)
                }
            }
        }
        .padding(16)
        .background(Theme.surface, in: .rect(cornerRadius: 22, style: .continuous))
    }

    private func row(_ muscle: ProgressReport.MuscleLoad, scaleMax: Double) -> some View {
        let days = muscle.lastTrained.map { Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: $0), to: Calendar.current.startOfDay(for: .now)).day ?? 0 }
        let overdue = (days ?? 0) >= 10

        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(muscle.group.name)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                if let last = muscle.lastTrained {
                    Text(Fmt.daysAgo(last))
                        .font(.caption2.weight(overdue ? .bold : .regular))
                        .foregroundStyle(overdue ? Theme.caution : Theme.inkSoft)
                }
            }
            .frame(width: nameWidth, alignment: .leading)

            GeometryReader { geo in
                let width = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.sunken)
                    Rectangle()
                        .fill(Theme.ink.opacity(0.1))
                        .frame(width: width * (bandHigh - bandLow) / scaleMax)
                        .offset(x: width * bandLow / scaleMax)
                    Capsule()
                        .fill(muscle.group.color)
                        .frame(width: muscle.weeklySets > 0 ? max(6, width * muscle.weeklySets / scaleMax) : 0)
                }
                .clipShape(.capsule)
            }
            .frame(height: 12)

            Text(Fmt.decimal(muscle.weeklySets))
                .font(.footnote.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.ink)
                .frame(width: valueWidth, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(muscle.group.name)
        .accessibilityValue("\(Fmt.decimal(muscle.weeklySets)) sets a week. Last trained \(muscle.lastTrained.map { Fmt.daysAgo($0).lowercased() } ?? "never").")
    }
}

// MARK: - Rows

/// A navigation link when there's a route, otherwise just the content.
struct RouteLink<Content: View>: View {
    let route: Route?
    @ViewBuilder let content: Content

    var body: some View {
        if let route {
            NavigationLink(value: route) { content }
                .buttonStyle(.plain)
        } else {
            content
        }
    }
}

struct RecordRow: View {
    let record: ProgressReport.Record
    var count = 1
    let unit: WeightUnit

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "trophy.fill")
                .font(.subheadline)
                .foregroundStyle(Theme.onYellow)
                .frame(width: 34, height: 34)
                .background(Theme.plateYellow, in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(record.lift.exerciseName)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.ink)
                Text(detail)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.daysAgo(record.session.date))
                    .font(.caption)
                    .foregroundStyle(Theme.inkSoft)
                if count > 1 {
                    Text("\(count) bests")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Theme.plateYellow.opacity(0.3), in: .capsule)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(.rect)
    }

    private var detail: String {
        var parts: [String] = []
        if let variant = record.lift.variantName { parts.append(variant) }
        parts.append(record.lift.topSet(record.session, unit))
        if record.lift.usesWeight {
            let gain = unit.fromKg(record.gain)
            parts.append("est. max +\(Fmt.number((gain * 10).rounded() / 10)) \(unit.label)")
        } else {
            parts.append("+\(Int(record.gain)) \(Int(record.gain) == 1 ? "rep" : "reps")")
        }
        return parts.joined(separator: ", ")
    }
}

struct TrendRow: View {
    let trend: ProgressReport.Trend
    let stalled: Bool
    let unit: WeightUnit

    var body: some View {
        let color = trend.lift.primaryGroup?.color ?? Theme.ink
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3)
                .fill(color)
                .frame(width: 6, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(trend.lift.exerciseName)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            Sparkline(values: trend.points, color: color)
                .frame(width: 64, height: 26)
            VStack(alignment: .trailing, spacing: 0) {
                Text(stalled ? "\(trend.lift.sessionsSinceBest)" : Fmt.percent(trend.change))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(stalled ? Theme.caution : Theme.up)
                if stalled {
                    Text("sessions")
                        .font(.caption2)
                        .foregroundStyle(Theme.inkSoft)
                }
            }
            .frame(width: 56, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        let variant = trend.lift.variantName
        if stalled, let best = trend.lift.bestSession {
            let text = "best \(trend.lift.topSet(best, unit)) on \(best.date.formatted(.dateTime.day().month(.abbreviated)))"
            return variant.map { "\($0), \(text)" } ?? "B" + text.dropFirst()
        }
        return variant ?? "\(trend.points.count) sessions"
    }
}

#Preview {
    ProgressScreen(path: .constant([]))
        .modelContainer(DemoData.previewContainer)
}
