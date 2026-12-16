//
//  OverviewWidget.swift
//  fitWidgets
//
//  The overview card: workouts, sets, weight lifted and records, against the period before.
//

import SwiftUI
import WidgetKit

struct OverviewWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "Overview", intent: ProgressPeriodIntent.self, provider: ProgressProvider<ProgressPeriodIntent>()) { entry in
            OverviewEntryView(entry: entry)
        }
        .configurationDisplayName("Training overview")
        .description("Workouts, sets, weight lifted and new records, compared with the period before.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct OverviewEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ProgressEntry<ProgressPeriodIntent>

    var body: some View {
        ProgressWidgetBody(entry: entry) { report in
            OverviewWidgetContent(report: report, unit: entry.unit, family: family)
        }
    }
}

struct OverviewWidgetContent: View {
    let report: ProgressReport
    let unit: WeightUnit
    let family: WidgetFamily

    private struct Stat: Identifiable {
        let id: String
        let value: String
        let change: Double
        let format: (Double) -> String
    }

    private var stats: [Stat] {
        let current = report.current, previous = report.previous
        let count: (Double) -> String = { "\(Int($0))" }
        return [
            Stat(id: "Workouts", value: "\(current.workouts)", change: Double(current.workouts - previous.workouts), format: count),
            Stat(id: "Sets", value: "\(current.sets)", change: Double(current.sets - previous.sets), format: count),
            Stat(id: "Lifted", value: Fmt.volume(current.volumeKg, unit), change: current.volumeKg - previous.volumeKg) { Fmt.volume($0, unit) },
            Stat(id: "Records", value: "\(current.records)", change: Double(current.records - previous.records), format: count),
        ]
    }

    /// Changes only mean something when the period before had training in it.
    private var hasPrevious: Bool { report.previous.workouts > 0 }

    var body: some View {
        if family == .systemSmall { small } else { medium }
    }

    private var small: some View {
        let stats = stats
        return VStack(alignment: .leading, spacing: 0) {
            Text(report.range.lastPhrase)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
            Spacer(minLength: 6)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 12) {
                GridRow(alignment: .lastTextBaseline) { value(stats[0]); value(stats[1]) }
                GridRow(alignment: .lastTextBaseline) { value(stats[2]); value(stats[3]) }
            }
        }
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetTitle(title: "Training", detail: report.range.lastPhrase)
            Spacer(minLength: 8)
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                ForEach(stats) { stat in
                    VStack(alignment: .leading, spacing: 1) {
                        value(stat)
                        WidgetChange(change: stat.change, hasPrevious: hasPrevious, format: stat.format)
                            .padding(.top, 1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Spacer(minLength: 8)
            Divider().overlay(Theme.line)
            Spacer(minLength: 8)
            streak
        }
    }

    private func value(_ stat: Stat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(stat.value)
                .font(.stamp(.title3, .heavy))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .widgetAccentable()
            Text(stat.id)
                .font(.caption2)
                .foregroundStyle(Theme.inkSoft)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var streak: some View {
        let weeks = report.streakWeeks
        return HStack(spacing: 8) {
            Image(systemName: "calendar")
                .font(.caption2.weight(.bold))
                .foregroundStyle(Theme.ink)
                .frame(width: 22, height: 22)
                .background(Theme.plateYellow.opacity(0.3), in: .circle)
            Text(weeks > 0 ? "\(weeks) \(weeks == 1 ? "week" : "weeks") in a row" : "No workout in the last two weeks")
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Text("\(Fmt.decimal(report.workoutsPerWeek)) a week")
                .font(.caption)
                .foregroundStyle(Theme.inkSoft)
                .lineLimit(1)
        }
    }
}
