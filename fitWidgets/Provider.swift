//
//  Provider.swift
//  fitWidgets
//
//  Configuration and timelines shared by every progress widget.
//

import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Configuration

extension ProgressRange: nonisolated AppEnum {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Period" }
    static var caseDisplayRepresentations: [ProgressRange: DisplayRepresentation] {
        [.weeks4: "Last 4 weeks", .weeks12: "Last 12 weeks", .months6: "Last 6 months", .year: "Last year"]
    }
}

/// Every progress widget looks at one period, like the picker on the Progress tab.
protocol PeriodIntent: WidgetConfigurationIntent {
    var range: ProgressRange { get }
}

struct ProgressPeriodIntent: PeriodIntent {
    static let title: LocalizedStringResource = "Period"
    static let description = IntentDescription("Choose how far back the widget looks.")

    @Parameter(title: "Period", default: .weeks4)
    var range: ProgressRange
}

enum WeeklyMetric: String, nonisolated AppEnum {
    case volume, sets, workouts

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Bars" }
    static var caseDisplayRepresentations: [WeeklyMetric: DisplayRepresentation] {
        [.volume: "Volume", .sets: "Sets", .workouts: "Workouts"]
    }
}

struct WeeklyTrainingIntent: PeriodIntent {
    static let title: LocalizedStringResource = "Weekly training"
    static let description = IntentDescription("Choose the period and what the bars show.")

    @Parameter(title: "Period", default: .weeks12)
    var range: ProgressRange

    @Parameter(title: "Bars", default: .volume)
    var metric: WeeklyMetric
}

// MARK: - Timeline

struct ProgressEntry<Intent: PeriodIntent>: TimelineEntry {
    let date: Date
    let configuration: Intent
    let unit: WeightUnit
    /// Nil until the app has saved a history for the widgets.
    let report: ProgressReport?
}

struct ProgressProvider<Intent: PeriodIntent>: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ProgressEntry<Intent> {
        let configuration = Intent()
        return ProgressEntry(date: .now, configuration: configuration, unit: .kg,
                             report: ProgressReport(log: .sample(), range: configuration.range))
    }

    func snapshot(for configuration: Intent, in context: Context) async -> ProgressEntry<Intent> {
        let saved = ProgressSnapshot.load()
        // The widget gallery shows sample training until there's real training to show.
        if context.isPreview, saved?.log.workouts.isEmpty ?? true {
            return ProgressEntry(date: .now, configuration: configuration, unit: .kg,
                                 report: ProgressReport(log: .sample(), range: configuration.range))
        }
        return entry(at: .now, configuration, saved)
    }

    func timeline(for configuration: Intent, in context: Context) async -> Timeline<ProgressEntry<Intent>> {
        let saved = ProgressSnapshot.load()
        // "3 days ago", streaks and the current week move at midnight, so render the coming
        // week of days now. The app asks for a fresh timeline whenever the history changes.
        let calendar = Calendar.current
        var dates = [Date.now]
        var day = calendar.startOfDay(for: .now)
        for _ in 0..<7 {
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            dates.append(next)
            day = next
        }
        return Timeline(entries: dates.map { entry(at: $0, configuration, saved) }, policy: .atEnd)
    }

    private func entry(at date: Date, _ configuration: Intent, _ saved: ProgressSnapshot?) -> ProgressEntry<Intent> {
        ProgressEntry(
            date: date,
            configuration: configuration,
            unit: saved?.unit ?? .kg,
            report: saved.map { ProgressReport(log: $0.log, range: configuration.range, now: date) }
        )
    }
}
