//
//  RecordsWidget.swift
//  fitWidgets
//
//  The records card: the latest best of each lift.
//

import SwiftUI
import WidgetKit

struct RecordsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "Records", intent: ProgressPeriodIntent.self, provider: ProgressProvider<ProgressPeriodIntent>()) { entry in
            RecordsEntryView(entry: entry)
        }
        .configurationDisplayName("New records")
        .description("Your latest bests, and how much they beat the one before.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct RecordsEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ProgressEntry<ProgressPeriodIntent>

    var body: some View {
        // A small widget shows one record, so a tap opens its exercise.
        let small = family == .systemSmall
        ProgressWidgetBody(entry: entry, link: { small ? DeepLink.about($0.records.first?.lift.id).url : DeepLink.progress.url }) { report in
            RecordsWidgetContent(report: report, unit: entry.unit, family: family, now: entry.date)
        }
    }
}

struct RecordsWidgetContent: View {
    let report: ProgressReport
    let unit: WeightUnit
    let family: WidgetFamily
    let now: Date

    var body: some View {
        let grouped = report.recordsByLift
        if grouped.isEmpty {
            WidgetNote(title: "No new bests", message: "Nothing beat your best in the last \(report.range.phrase) yet.")
        } else if family == .systemSmall, let latest = grouped.first?.record {
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .top) {
                    trophy(size: 28)
                    Spacer()
                    Text(Fmt.daysAgo(latest.session.date, now: now))
                        .font(.caption2)
                        .foregroundStyle(Theme.inkSoft)
                }
                Spacer(minLength: 6)
                Text(latest.lift.exerciseName)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                Text(latest.lift.topSet(latest.session, unit))
                    .font(.stamp(.subheadline, .heavy).monospacedDigit())
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .widgetAccentable()
                Text(gain(latest))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.up)
                    .lineLimit(1)
            }
        } else {
            let rows = Array(grouped.prefix(family == .systemLarge ? 7 : 3))
            VStack(alignment: .leading, spacing: family == .systemLarge ? 12 : 8) {
                WidgetTitle(title: "New records", detail: "\(report.records.count) in \(report.range.short)")
                ForEach(rows, id: \.record.id) { item in
                    Link(destination: DeepLink.lift(item.record.lift.id).url) {
                        row(item.record, count: item.count)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func row(_ record: ProgressReport.Record, count: Int) -> some View {
        HStack(spacing: 9) {
            trophy(size: 24)
            VStack(alignment: .leading, spacing: 0) {
                Text(record.lift.exerciseName)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(detail(record))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 1) {
                Text(Fmt.daysAgo(record.session.date, now: now))
                    .font(.caption2)
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(1)
                if count > 1 {
                    Text("\(count) bests")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 5)
                        .background(Theme.plateYellow.opacity(0.3), in: .capsule)
                }
            }
        }
    }

    private func trophy(size: CGFloat) -> some View {
        Image(systemName: "trophy.fill")
            .font(.system(size: size * 0.45))
            .foregroundStyle(Theme.onYellow)
            .frame(width: size, height: size)
            .background(Theme.plateYellow, in: .circle)
            .widgetAccentable()
    }

    /// "Barbell, 85 kg × 5, +2.9 kg"
    private func detail(_ record: ProgressReport.Record) -> String {
        var parts: [String] = []
        if let variant = record.lift.variantName, record.lift.hasOtherVariants { parts.append(variant) }
        parts.append(record.lift.topSet(record.session, unit))
        parts.append(shortGain(record))
        return parts.joined(separator: ", ")
    }

    private func gain(_ record: ProgressReport.Record) -> String {
        record.lift.usesWeight ? "Est. max \(shortGain(record))" : shortGain(record)
    }

    private func shortGain(_ record: ProgressReport.Record) -> String {
        if record.lift.usesWeight {
            let gain = unit.fromKg(record.gain)
            return "+\(Fmt.number((gain * 10).rounded() / 10)) \(unit.label)"
        }
        let reps = Int(record.gain)
        return "+\(reps) \(reps == 1 ? "rep" : "reps")"
    }
}
