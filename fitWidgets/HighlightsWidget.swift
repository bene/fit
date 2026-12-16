//
//  HighlightsWidget.swift
//  fitWidgets
//
//  The highlights card: climbing lifts, stalls, muscles left alone, training balance.
//

import SwiftUI
import WidgetKit

struct HighlightsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "Highlights", intent: ProgressPeriodIntent.self, provider: ProgressProvider<ProgressPeriodIntent>()) { entry in
            HighlightsEntryView(entry: entry)
        }
        .configurationDisplayName("Highlights")
        .description("What stands out: lifts that are climbing or stuck, and muscles you haven't trained in a while.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct HighlightsEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ProgressEntry<ProgressPeriodIntent>

    var body: some View {
        // A small widget shows one highlight, so a tap opens what it's about.
        let small = family == .systemSmall
        ProgressWidgetBody(entry: entry, link: { small ? DeepLink.about($0.insights.first?.liftID).url : DeepLink.progress.url }) { report in
            HighlightsWidgetContent(report: report, family: family)
        }
    }
}

struct HighlightsWidgetContent: View {
    let report: ProgressReport
    let family: WidgetFamily

    private var limit: Int {
        switch family {
        case .systemSmall: 1
        case .systemMedium: 2
        default: 4
        }
    }

    var body: some View {
        let insights = Array(report.insights.prefix(limit))
        if insights.isEmpty {
            WidgetNote(title: "Nothing stands out", message: "Climbing lifts, stalls and muscles left alone show up here.")
        } else if family == .systemSmall, let insight = insights.first {
            VStack(alignment: .leading, spacing: 4) {
                icon(insight, size: 28)
                Spacer(minLength: 6)
                Text(insight.title)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(3)
                Text(insight.detail)
                    .font(.caption2)
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(3)
            }
        } else {
            VStack(alignment: .leading, spacing: family == .systemLarge ? 14 : 9) {
                WidgetTitle(title: "Highlights", detail: report.range.lastPhrase)
                ForEach(insights) { insight in
                    Link(destination: DeepLink.about(insight.liftID).url) {
                        row(insight)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func row(_ insight: ProgressReport.Insight) -> some View {
        HStack(alignment: .top, spacing: 10) {
            icon(insight, size: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(insight.title)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(insight.detail)
                    .font(.caption2)
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(family == .systemLarge ? 3 : 2)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
    }

    private func icon(_ insight: ProgressReport.Insight, size: CGFloat) -> some View {
        let tone: Color = switch insight.tone {
        case .good: Theme.up
        case .attention: Theme.caution
        case .neutral: Theme.ink
        }
        return Image(systemName: insight.symbol)
            .font(.system(size: size * 0.45, weight: .bold))
            .foregroundStyle(tone)
            .frame(width: size, height: size)
            .background(tone.opacity(0.14), in: .circle)
            .widgetAccentable()
    }
}
