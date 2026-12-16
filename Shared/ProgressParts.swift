//
//  ProgressParts.swift
//  fit
//
//  Small pieces of the progress cards, shared with the widgets.
//

import SwiftUI
import Charts

/// "+4" with an arrow, compared with the previous period.
struct ChangeLabel: View {
    let change: Double
    let hasPrevious: Bool
    let format: (Double) -> String

    var body: some View {
        if !hasPrevious {
            Text("No earlier data")
                .font(.caption)
                .foregroundStyle(Theme.inkFaint)
        } else {
            let up = change > 0.0001, down = change < -0.0001
            HStack(spacing: 3) {
                Image(systemName: up ? "arrow.up.right" : down ? "arrow.down.right" : "equal")
                    .imageScale(.small)
                Text(up || down ? "\(up ? "+" : "−")\(format(abs(change)))" : "Same")
            }
            .font(.caption.weight(.bold).monospacedDigit())
            .foregroundStyle(up ? Theme.up : down ? Theme.down : Theme.inkSoft)
            .accessibilityLabel(up || down ? "\(up ? "Up" : "Down") \(format(abs(change))) on the previous period" : "Same as the previous period")
        }
    }
}

/// A tiny line of values with the latest one marked.
struct Sparkline: View {
    let values: [Double]
    let color: Color

    /// At least 15% of the peak tall, so a 1-rep wobble doesn't look like a crash.
    private var domain: ClosedRange<Double> {
        let low = values.min() ?? 0, high = values.max() ?? 1
        let span = max(high - low, abs(high) * 0.15, 0.001)
        let mid = (low + high) / 2
        return (mid - span / 2)...(mid + span / 2)
    }

    var body: some View {
        Chart {
            ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                LineMark(x: .value("Session", index), y: .value("Value", value))
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
            }
            if let last = values.last {
                PointMark(x: .value("Session", values.count - 1), y: .value("Value", last))
                    .foregroundStyle(color)
                    .symbolSize(24)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: domain)
        .chartLegend(.hidden)
        .accessibilityHidden(true)
    }
}
