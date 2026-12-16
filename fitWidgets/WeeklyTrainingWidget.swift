//
//  WeeklyTrainingWidget.swift
//  fitWidgets
//
//  The weekly training card: a bar per week with the weekly average.
//

import Charts
import SwiftUI
import WidgetKit

struct WeeklyTrainingWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "WeeklyTraining", intent: WeeklyTrainingIntent.self, provider: ProgressProvider<WeeklyTrainingIntent>()) { entry in
            WeeklyTrainingEntryView(entry: entry)
        }
        .configurationDisplayName("Weekly training")
        .description("Volume, sets or workouts each week, with your weekly average.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct WeeklyTrainingEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ProgressEntry<WeeklyTrainingIntent>

    var body: some View {
        ProgressWidgetBody(entry: entry) { report in
            WeeklyTrainingWidgetContent(weeks: report.weeks, range: report.range, metric: entry.configuration.metric,
                                        unit: entry.unit, family: family, now: entry.date)
        }
    }
}

struct WeeklyTrainingWidgetContent: View {
    let weeks: [ProgressReport.Week]
    let range: ProgressRange
    let metric: WeeklyMetric
    let unit: WeightUnit
    let family: WidgetFamily
    let now: Date

    private var currentWeek: Date? { Calendar.current.dateInterval(of: .weekOfYear, for: now)?.start }

    /// Completed weeks only: the current one would drag the average down.
    private var average: Double {
        let completed = weeks.filter { $0.start != currentWeek }
        return completed.isEmpty ? 0 : completed.reduce(0) { $0 + value($1) } / Double(completed.count)
    }

    var body: some View {
        switch family {
        case .systemSmall: small
        default: wide
        }
    }

    private var small: some View {
        let thisWeek = weeks.last { $0.start == currentWeek }
        return VStack(alignment: .leading, spacing: 0) {
            Text("This week")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
            Text(format(thisWeek.map(value) ?? 0))
                .font(.stamp(.title2, .heavy))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .widgetAccentable()
            Text("Average \(format(average))")
                .font(.caption2)
                .foregroundStyle(Theme.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            chart(Array(weeks.suffix(8)), axes: false)
        }
    }

    private var wide: some View {
        let large = family == .systemLarge
        return VStack(alignment: .leading, spacing: 0) {
            WidgetTitle(title: title, detail: range.lastPhrase)
            Text("\(format(average)) a week on average")
                .font(.caption2)
                .foregroundStyle(Theme.inkSoft)
                .padding(.top, 2)
            chart(weeks, axes: large)
                .padding(.top, large ? 14 : 8)
            if large {
                HStack(spacing: 14) {
                    legendItem(Theme.ink.opacity(0.85), "Completed weeks")
                    legendItem(Theme.plateYellow, "This week so far")
                }
                .font(.caption2)
                .foregroundStyle(Theme.inkSoft)
                .padding(.top, 10)
            }
        }
    }

    private var title: String {
        switch metric {
        case .volume: "Weekly volume"
        case .sets: "Weekly sets"
        case .workouts: "Workouts a week"
        }
    }

    private func chart(_ shown: [ProgressReport.Week], axes: Bool) -> some View {
        let current = currentWeek
        let average = average
        return Chart {
            ForEach(shown) { week in
                BarMark(
                    x: .value("Week", week.start, unit: .weekOfYear),
                    y: .value(title, plotted(value(week)))
                )
                .foregroundStyle(week.start == current ? Theme.plateYellow : Theme.ink.opacity(0.85))
                .cornerRadius(2)
            }
            if average > 0 {
                RuleMark(y: .value("Average", plotted(average)))
                    .foregroundStyle(Theme.inkSoft)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine().foregroundStyle(Theme.line)
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(axisLabel(number))
                            .foregroundStyle(Theme.inkSoft)
                    }
                }
            }
        }
        .chartYAxis(axes ? .visible : .hidden)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) {
                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .chartXAxis(family == .systemSmall ? .hidden : .visible)
        .widgetAccentable()
    }

    private func legendItem(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 9, height: 9)
            Text(label)
        }
    }

    /// In kg for volume, so it can be formatted in tonnes.
    private func value(_ week: ProgressReport.Week) -> Double {
        switch metric {
        case .volume: week.volumeKg
        case .sets: Double(week.sets)
        case .workouts: Double(week.workouts)
        }
    }

    /// What the chart draws: volume in the chosen unit.
    /// Plotted volume is in the display unit: tonnes for kg, thousands for lb.
    private func axisLabel(_ number: Double) -> String {
        guard metric == .volume, number > 0 else { return number.formatted(.number.notation(.compactName)) }
        return switch unit {
        case .kg: "\((number / 1000).formatted(.number.precision(.fractionLength(0...1)))) t"
        case .lb: "\(number.formatted(.number.notation(.compactName))) lb"
        }
    }

    private func plotted(_ value: Double) -> Double {
        metric == .volume ? unit.fromKg(value) : value
    }

    private func format(_ value: Double) -> String {
        switch metric {
        case .volume: Fmt.volume(value, unit)
        case .sets: "\(Fmt.decimal(value)) sets"
        case .workouts: "\(Fmt.decimal(value)) workouts"
        }
    }
}
