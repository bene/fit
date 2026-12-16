//
//  TrendsWidget.swift
//  fitWidgets
//
//  The strength trends card: lifts that are climbing, and lifts that have stalled.
//

import SwiftUI
import WidgetKit

struct TrendsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "Trends", intent: ProgressPeriodIntent.self, provider: ProgressProvider<ProgressPeriodIntent>()) { entry in
            TrendsEntryView(entry: entry)
        }
        .configurationDisplayName("Strength trends")
        .description("Which lifts are climbing, and which haven't set a best in a while.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct TrendsEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ProgressEntry<ProgressPeriodIntent>

    var body: some View {
        // A small widget shows one lift, so a tap opens it.
        let small = family == .systemSmall
        ProgressWidgetBody(entry: entry, link: { small ? DeepLink.about(TrendsWidgetContent.headline($0)?.lift.id).url : DeepLink.progress.url }) { report in
            TrendsWidgetContent(report: report, unit: entry.unit, family: family)
        }
    }
}

struct TrendsWidgetContent: View {
    let report: ProgressReport
    let unit: WeightUnit
    let family: WidgetFamily

    /// The lift a small widget shows: the biggest climber, preferring weighted lifts.
    static func headline(_ report: ProgressReport) -> ProgressReport.Trend? {
        report.improving.first(where: \.lift.usesWeight) ?? report.improving.first
    }

    var body: some View {
        if report.improving.isEmpty && report.stalled.isEmpty {
            WidgetNote(title: "No trends yet", message: "Lifts trained 3 or more times in the period show their direction here.")
        } else if family == .systemSmall {
            small
        } else {
            wide
        }
    }

    @ViewBuilder
    private var small: some View {
        if let trend = Self.headline(report) {
            let color = trend.lift.primaryGroup?.color ?? Theme.ink
            VStack(alignment: .leading, spacing: 0) {
                Text(trend.lift.exerciseName)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                Text(trend.lift.usesWeight ? "Estimated max" : "Best set")
                    .font(.caption2)
                    .foregroundStyle(Theme.inkSoft)
                Spacer(minLength: 4)
                Text(Fmt.percent(trend.change))
                    .font(.stamp(.title2, .heavy))
                    .foregroundStyle(Theme.up)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .widgetAccentable()
                Sparkline(values: trend.points, color: color)
                    .frame(height: 30)
                    .padding(.top, 4)
            }
        } else {
            WidgetNote(title: "Nothing climbing", message: "No lift has improved over the last \(report.range.phrase).")
        }
    }

    private var wide: some View {
        let large = family == .systemLarge
        let improving = Array(report.improving.prefix(large ? 4 : 3))
        let stalled = Array(report.stalled.prefix(large ? 3 : max(0, 3 - improving.count)))
        return VStack(alignment: .leading, spacing: large ? 10 : 8) {
            WidgetTitle(title: "Strength trends", detail: report.range.lastPhrase)
            if large, !improving.isEmpty { groupLabel("Moving up") }
            ForEach(improving) { row($0, stalled: false) }
            if !stalled.isEmpty {
                if large { groupLabel("Stalled").padding(.top, 4) }
                ForEach(stalled) { row($0, stalled: true) }
            }
            Spacer(minLength: 0)
        }
    }

    private func groupLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .foregroundStyle(Theme.inkSoft)
    }

    private func row(_ trend: ProgressReport.Trend, stalled: Bool) -> some View {
        let color = trend.lift.primaryGroup?.color ?? Theme.ink
        return Link(destination: DeepLink.lift(trend.lift.id).url) {
            HStack(spacing: 9) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(color)
                    .frame(width: 4, height: 24)
                    .widgetAccentable()
                VStack(alignment: .leading, spacing: 0) {
                    Text(trend.lift.exerciseName)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Text(subtitle(trend, stalled: stalled))
                        .font(.caption2)
                        .foregroundStyle(Theme.inkSoft)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                Sparkline(values: trend.points, color: color)
                    .frame(width: 54, height: 20)
                Text(stalled ? "\(trend.lift.sessionsSinceBest)×" : Fmt.percent(trend.change))
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(stalled ? Theme.caution : Theme.up)
                    .frame(width: 42, alignment: .trailing)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trend.lift.name)
        .accessibilityValue(stalled ? "No new best in \(trend.lift.sessionsSinceBest) sessions" : "Up \(Fmt.percent(trend.change, signed: false))")
    }

    private func subtitle(_ trend: ProgressReport.Trend, stalled: Bool) -> String {
        if stalled {
            return "No best in \(trend.lift.sessionsSinceBest) sessions"
        }
        let what = trend.lift.usesWeight ? "Estimated max" : "Best set"
        if let variant = trend.lift.variantName, trend.lift.hasOtherVariants { return "\(variant), \(what.lowercased())" }
        return what
    }
}
