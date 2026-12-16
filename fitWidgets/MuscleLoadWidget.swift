//
//  MuscleLoadWidget.swift
//  fitWidgets
//
//  The muscle card: average weekly sets per muscle against the 10 to 20 set range.
//

import SwiftUI
import WidgetKit

struct MuscleLoadWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "MuscleLoad", intent: ProgressPeriodIntent.self, provider: ProgressProvider<ProgressPeriodIntent>()) { entry in
            MuscleLoadEntryView(entry: entry)
        }
        .configurationDisplayName("Sets per muscle")
        .description("Average sets a week for each muscle, against the 10 to 20 sets many lifters aim for.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct MuscleLoadEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ProgressEntry<ProgressPeriodIntent>

    var body: some View {
        ProgressWidgetBody(entry: entry) { report in
            MuscleLoadWidgetContent(muscles: report.muscles, range: report.range, family: family, now: entry.date)
        }
    }
}

struct MuscleLoadWidgetContent: View {
    let muscles: [ProgressReport.MuscleLoad]
    let range: ProgressRange
    let family: WidgetFamily
    let now: Date

    private let bandLow = 10.0
    private let bandHigh = 20.0

    var body: some View {
        let large = family == .systemLarge
        let shown = Array(muscles.prefix(large ? 11 : 4))
        let scaleMax = max(24, (muscles.map(\.weeklySets).max() ?? 0) * 1.1)

        VStack(alignment: .leading, spacing: large ? 9 : 8) {
            WidgetTitle(title: "Weekly sets", detail: range.lastPhrase)
            if large {
                Text("Average sets a week for each muscle. Shaded: 10 to 20 sets.")
                    .font(.caption2)
                    .foregroundStyle(Theme.inkSoft)
                    .padding(.bottom, 2)
            }
            ForEach(shown) { muscle in
                row(muscle, scaleMax: scaleMax)
            }
            Spacer(minLength: 0)
        }
    }

    private func row(_ muscle: ProgressReport.MuscleLoad, scaleMax: Double) -> some View {
        let overdue = muscle.isOverdue(now: now)
        return HStack(spacing: 8) {
            HStack(spacing: 3) {
                if overdue {
                    Image(systemName: "clock.fill")
                        .font(.system(size: 8, weight: .bold))
                }
                Text(muscle.group.name)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(overdue ? Theme.caution : Theme.ink)
            .frame(width: 80, alignment: .leading)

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
                        .frame(width: muscle.weeklySets > 0 ? max(5, width * muscle.weeklySets / scaleMax) : 0)
                        .widgetAccentable()
                }
                .clipShape(.capsule)
            }
            .frame(height: 8)

            Text(Fmt.decimal(muscle.weeklySets))
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.ink)
                .frame(width: 30, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(muscle.group.name)
        .accessibilityValue("\(Fmt.decimal(muscle.weeklySets)) sets a week\(overdue ? ", not trained in a while" : "")")
    }
}
