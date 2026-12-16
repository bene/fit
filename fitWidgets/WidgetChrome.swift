//
//  WidgetChrome.swift
//  fitWidgets
//
//  The frame every progress widget sits in.
//

import SwiftUI
import WidgetKit

/// The card around a widget: its background, where a tap goes, and the empty state for
/// before anything has been logged.
struct ProgressWidgetBody<Intent: PeriodIntent, Content: View>: View {
    let entry: ProgressEntry<Intent>
    /// Where a tap outside any row goes.
    var link: (ProgressReport) -> URL = { _ in DeepLink.progress.url }
    @ViewBuilder let content: (ProgressReport) -> Content

    var body: some View {
        Group {
            if let report = entry.report, report.hasAnyData {
                content(report)
                    .widgetURL(link(report))
            } else {
                WidgetNote(title: "No workouts yet", message: "Log a set in fit and your training shows up here.")
                    .widgetURL(DeepLink.progress.url)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(Theme.surface, for: .widget)
    }
}

/// Title on the left, the period on the right.
struct WidgetTitle: View {
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title)
                .font(.stamp(.footnote, .heavy))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
            Spacer(minLength: 4)
            if let detail {
                Text(detail)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(1)
            }
        }
    }
}

/// For a widget with nothing to show: what's missing and how to get it.
struct WidgetNote: View {
    let title: String
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            PlateStripe(groups: [.back, .quads, .chest], height: 6)
                .frame(width: 54)
            Spacer(minLength: 8)
            Text(title)
                .font(.stamp(.footnote, .heavy))
                .foregroundStyle(Theme.ink)
            Text(message)
                .font(.caption)
                .foregroundStyle(Theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// "+5" with an arrow against the period before, or a dash when there was none.
struct WidgetChange: View {
    let change: Double
    let hasPrevious: Bool
    let format: (Double) -> String

    var body: some View {
        if hasPrevious {
            let up = change > 0.0001, down = change < -0.0001
            HStack(spacing: 2) {
                Image(systemName: up ? "arrow.up.right" : down ? "arrow.down.right" : "equal")
                    .imageScale(.small)
                Text(up || down ? "\(up ? "+" : "−")\(format(abs(change)))" : "Same")
            }
            .font(.caption2.weight(.bold).monospacedDigit())
            .foregroundStyle(up ? Theme.up : down ? Theme.down : Theme.inkSoft)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        } else {
            Text("–")
                .font(.caption2.weight(.bold))
                .foregroundStyle(Theme.inkFaint)
                .accessibilityLabel("No earlier data")
        }
    }
}

extension ProgressRange {
    /// "Last 4 weeks", "Last year"
    var lastPhrase: String { "Last \(phrase)" }
}
