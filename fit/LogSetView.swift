//
//  LogSetView.swift
//  fit
//
//  The screen you spend your rest periods on. Last session's sets sit as
//  ghosts on the left of the ladder; today's fill in on the right.
//

import SwiftUI
import SwiftData

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

struct LogSetView: View {
    enum Field: Hashable { case weight, reps }

    let exercise: Exercise

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Workout.endedAt, order: .reverse) private var workouts: [Workout]
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .kg
    @AppStorage(SettingsKey.barWeightKg) private var barWeightKg: Double = 20

    @State private var variant: ExerciseVariant?
    @State private var weight: Double = 0
    @State private var reps: Double = 8
    @State private var logCount = 0
    @State private var celebration = 0
    @State private var showEditor = false
    @FocusState private var focus: Field?

    init(exercise: Exercise, variant: ExerciseVariant?) {
        self.exercise = exercise
        _variant = State(initialValue: variant ?? History.defaultVariant(for: exercise))
    }

    // MARK: Derived state

    private struct Snapshot {
        let active: Workout?
        let today: [SetEntry]
        let last: Session?
        /// Best set before the current workout: what today's sets compete against.
        let bestBefore: SetEntry?
    }

    private var snapshot: Snapshot {
        let active = workouts.first { WorkoutGrouping.isActive($0) }
        let sessions = History.sessions(of: exercise, variant: variant)
        let today = active.flatMap { workout in sessions.first { $0.workout == workout }?.sets } ?? []
        let previous = sessions.filter { $0.workout != active }
        let best = previous.flatMap(\.sets).max { $0.estimatedOneRepMax < $1.estimatedOneRepMax }
        return Snapshot(active: active, today: today, last: previous.first, bestBefore: best)
    }

    private var isBodyweight: Bool { variant?.equipment == .bodyweight }

    // MARK: Body

    var body: some View {
        if exercise.isDeleted || exercise.modelContext == nil {
            ContentUnavailableView("Exercise deleted", systemImage: "trash")
                .screenBackground()
        } else {
            main
        }
    }

    private var main: some View {
        let state = snapshot
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    if !exercise.sortedVariants.isEmpty { variantPicker }
                    lastTimeSummary(state)
                    ladder(state)
                    if let last = state.last, !state.today.isEmpty {
                        ProgressCompare(today: state.today, last: last.sets, unit: unit)
                            .transition(.opacity)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: logCount) {
                // Keep the next target row in view after each set.
                withAnimation(.snappy) { proxy.scrollTo("next-set", anchor: .center) }
            }
        }
        .screenBackground()
        .safeAreaInset(edge: .bottom, spacing: 0) { inputPanel(state) }
        .inlineNavigationTitle()
        .toolbar {
            if let active = state.active {
                ToolbarItem(placement: .principal) {
                    RestTimer(since: active.endedAt, onInk: false)
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    NavigationLink(value: Route.exercise(exercise, variant)) {
                        Label("History & progress", systemImage: "chart.xyaxis.line")
                    }
                    Button {
                        showEditor = true
                    } label: {
                        Label("Edit exercise", systemImage: "pencil")
                    }
                } label: {
                    Label("More", systemImage: "ellipsis")
                }
            }
            #if os(iOS)
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focus = nil }
                    .fontWeight(.semibold)
            }
            #endif
        }
        .sheet(isPresented: $showEditor) {
            ExerciseEditorView(exercise: exercise, onDelete: { dismiss() })
        }
        .onAppear { prefill(snapshot) }

        .onChange(of: variant) { prefill(snapshot) }
        .onChange(of: unit) { prefill(snapshot) }
        .sensoryFeedback(.impact(weight: .medium), trigger: logCount)
        .sensoryFeedback(.success, trigger: celebration)
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(exercise.name)
                .font(.stamp(.largeTitle))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
            if !exercise.muscleGroups.isEmpty {
                FlowLayout(spacing: 6, lineSpacing: 6) {
                    ForEach(exercise.muscleGroups) { MuscleTag(group: $0) }
                }
            }
        }
        .padding(.top, 4)
    }

    private var variantPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(exercise.sortedVariants) { item in
                    let selected = item == variant
                    Button {
                        withAnimation(.snappy) { variant = item }
                    } label: {
                        Label(item.name, systemImage: item.equipment.symbol)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(selected ? Theme.ground : Theme.ink)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(selected ? Theme.ink : Theme.surface, in: .capsule)
                            .overlay(Capsule().strokeBorder(selected ? .clear : Theme.line))
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(.horizontal, -20)
        .sensoryFeedback(.selection, trigger: variant)
    }

    // MARK: Last time

    @ViewBuilder
    private func lastTimeSummary(_ state: Snapshot) -> some View {
        if let last = state.last {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Last time")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.inkSoft)
                    Text(Fmt.daysAgo(last.date))
                        .font(.stamp(.title2, .heavy))
                        .foregroundStyle(Theme.ink)
                    Text("\(last.date.formatted(.dateTime.weekday(.wide).day().month())), \(last.sets.count) \(last.sets.count == 1 ? "set" : "sets")")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                }
                Spacer(minLength: 0)
                if let best = state.bestBefore {
                    VStack(alignment: .trailing, spacing: 3) {
                        Label("Best", systemImage: "trophy.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.inkSoft)
                        Text(Fmt.set(best, unit))
                            .font(.stamp(.title3, .heavy))
                            .foregroundStyle(Theme.ink)
                            .monospacedDigit()
                        if best.reps > 1, best.weightKg > 0 {
                            Text("≈ \(Fmt.weightWithUnit(best.estimatedOneRepMax.rounded(), unit)) for 1 rep")
                                .font(.footnote)
                                .foregroundStyle(Theme.inkSoft)
                        }
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("First time")
                    .font(.stamp(.title2, .heavy))
                    .foregroundStyle(Theme.ink)
                Text("Nothing logged for \(variant.map { "the \($0.name.lowercased()) variant" } ?? "this exercise") yet. Today's sets become the numbers to beat next time.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Ladder

    private func ladder(_ state: Snapshot) -> some View {
        let lastSets = state.last?.sets ?? []
        let rows = max(lastSets.count, state.today.count + 1)

        return VStack(spacing: 4) {
            HStack(spacing: 12) {
                Text("Set").frame(width: 28, alignment: .leading)
                Text(state.last == nil ? "Last time" : Fmt.daysAgo(state.last!.date))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Today").frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.inkSoft)
            .padding(.horizontal, 14)
            .padding(.bottom, 4)

            ForEach(0..<rows, id: \.self) { index in
                // A set is a new best only if it beats everything before it, today's earlier sets included.
                let priorBest = ([state.bestBefore] + state.today.prefix(index).map { Optional($0) })
                    .compactMap { $0 }
                    .max { $0.estimatedOneRepMax < $1.estimatedOneRepMax }
                ladderRow(
                    index: index,
                    last: lastSets[safe: index],
                    today: state.today[safe: index],
                    isNext: index == state.today.count,
                    bestBefore: priorBest,
                    hasHistory: state.last != nil
                )
            }
        }
        .padding(8)
        .background(Theme.surface, in: .rect(cornerRadius: 22, style: .continuous))
        .animation(.spring(duration: 0.4, bounce: 0.25), value: state.today.count)
    }

    @ViewBuilder
    private func ladderRow(index: Int, last: SetEntry?, today: SetEntry?, isNext: Bool, bestBefore: SetEntry?, hasHistory: Bool) -> some View {
        let isNewBest = today.map { set in
            hasHistory && set.estimatedOneRepMax > (bestBefore?.estimatedOneRepMax ?? .infinity) + 0.001
        } ?? false

        HStack(alignment: .center, spacing: 12) {
            Text("\(index + 1)")
                .font(.stamp(.subheadline, .heavy))
                .foregroundStyle(isNext || today != nil ? Theme.ink : Theme.inkFaint)
                .frame(width: 28, alignment: .leading)

            // Ghost: last session.
            Group {
                if let last {
                    Text(Fmt.set(last, unit))
                        .foregroundStyle(Theme.inkSoft)
                } else {
                    Text("–").foregroundStyle(Theme.inkFaint)
                }
            }
            .font(.body.monospacedDigit())
            .frame(maxWidth: .infinity, alignment: .leading)

            // Today.
            Group {
                if let today {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(Fmt.set(today, unit))
                                .font(.body.weight(.bold).monospacedDigit())
                                .foregroundStyle(Theme.ink)
                            if isNewBest {
                                Image(systemName: "trophy.fill")
                                    .font(.caption)
                                    .foregroundStyle(Theme.plateYellow)
                                    .accessibilityLabel("New best")
                            }
                        }
                        DeltaLabel(today: today, last: last, unit: unit)
                    }
                    .contextMenu {
                        Button(role: .destructive) {
                            withAnimation { WorkoutGrouping.delete(today, in: context) }
                        } label: {
                            Label("Delete set", systemImage: "trash")
                        }
                    }
                    .transition(.asymmetric(insertion: .scale(scale: 0.8, anchor: .leading).combined(with: .opacity), removal: .opacity))
                } else if isNext {
                    Text(pendingText)
                        .font(.body.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Theme.ink.opacity(0.55))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Theme.ink.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        )
                        .contentTransition(.numericText())
                        .animation(.snappy, value: pendingText)
                } else {
                    Color.clear.frame(height: 1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(minHeight: 56)
        .id(isNext ? "next-set" : "set-\(index)")
        .background {
            if isNext {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.plateYellow.opacity(0.18))
            } else if isNewBest {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.up.opacity(0.08))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var pendingText: String {
        if isBodyweight && weight == 0 { return "\(Int(reps)) reps" }
        return "\(Fmt.weight(unit.toKg(weight), unit, bodyweight: isBodyweight)) \(unit.label) × \(Int(reps))"
    }

    // MARK: Input

    private func inputPanel(_ state: Snapshot) -> some View {
        VStack(spacing: 14) {
            if let variant, variant.equipment.usesPlates {
                PlateLoaderView(total: weight, bar: PlateMath.barWeight(kg: barWeightKg, in: unit), unit: unit)
            }
            HStack(spacing: 10) {
                ValueStepper(
                    label: isBodyweight ? "\(unit.label) added" : unit.label,
                    value: $weight,
                    step: unit.step,
                    range: 0...2000,
                    allowsDecimals: true,
                    focus: $focus,
                    field: .weight
                )
                ValueStepper(
                    label: "reps",
                    value: $reps,
                    step: 1,
                    range: 0...200,
                    allowsDecimals: false,
                    focus: $focus,
                    field: .reps
                )
            }
            Button {
                log(state)
            } label: {
                Text(state.today.isEmpty ? "Log set" : "Log set \(state.today.count + 1)")
                    .contentTransition(.numericText())
            }
            .buttonStyle(.plate)
            .disabled(Int(reps) <= 0)
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 10)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous)
                .fill(Theme.surface)
                .shadow(color: Theme.ink.opacity(0.08), radius: 18, y: -4)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    // MARK: Actions

    private func log(_ state: Snapshot) {
        focus = nil
        let repsValue = Int(reps)
        guard repsValue > 0 else { return }
        let entry = withAnimation(.spring(duration: 0.4, bounce: 0.3)) {
            WorkoutGrouping.logSet(
                exercise: exercise,
                variant: variant,
                weightKg: unit.toKg(weight),
                reps: repsValue,
                in: context
            )
        }
        logCount += 1
        if let best = state.bestBefore, entry.estimatedOneRepMax > best.estimatedOneRepMax + 0.001 {
            celebration += 1
        }

        // Aim the next set at last session's matching set; keep today's weight.
        let nextIndex = (state.active == nil ? 0 : state.today.count) + 1
        if let target = state.last?.sets[safe: nextIndex] {
            withAnimation(.snappy) { reps = Double(target.reps) }
        }
    }

    private func prefill(_ state: Snapshot) {
        if let lastToday = state.today.last {
            weight = unit.fromKg(lastToday.weightKg)
            reps = Double(state.last?.sets[safe: state.today.count]?.reps ?? lastToday.reps)
        } else if let first = state.last?.sets.first {
            weight = unit.fromKg(first.weightKg)
            reps = Double(first.reps)
        } else if let any = exercise.allSets.max(by: { $0.timestamp < $1.timestamp }), !isBodyweight {
            weight = unit.fromKg(any.weightKg)
            reps = Double(any.reps)
        } else {
            weight = variant?.equipment.usesPlates == true ? PlateMath.barWeight(kg: barWeightKg, in: unit) : 0
            reps = 8
        }
    }
}

// MARK: - Delta label

struct DeltaLabel: View {
    let today: SetEntry
    let last: SetEntry?
    let unit: WeightUnit

    var body: some View {
        if let last {
            let dw = unit.fromKg(today.weightKg) - unit.fromKg(last.weightKg)
            let dr = today.reps - last.reps
            let d1 = today.estimatedOneRepMax - last.estimatedOneRepMax
            let parts = [
                abs(dw) > 0.01 ? "\(dw > 0 ? "+" : "−")\(Fmt.number(abs(dw))) \(unit.label)" : nil,
                dr != 0 ? "\(dr > 0 ? "+" : "−")\(abs(dr)) \(abs(dr) == 1 ? "rep" : "reps")" : nil,
            ].compactMap { $0 }
            let up = d1 > 0.01 || (d1 == 0 && dr > 0)
            let down = d1 < -0.01 || (d1 == 0 && dr < 0)
            Label(parts.isEmpty ? "Matched" : parts.joined(separator: ", "),
                  systemImage: up ? "arrow.up.right" : down ? "arrow.down.right" : "equal")
                .font(.caption.weight(.bold))
                .foregroundStyle(up ? Theme.up : down ? Theme.down : Theme.inkSoft)
                .labelStyle(DeltaLabelStyle())
        } else {
            Text("Extra set")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
        }
    }
}

private struct DeltaLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon.imageScale(.small)
            configuration.title
        }
    }
}

// MARK: - Progress compare

/// Today's running volume against last session's total, with last time as a marker to pass.
struct ProgressCompare: View {
    let today: [SetEntry]
    let last: [SetEntry]
    let unit: WeightUnit

    var body: some View {
        let usesVolume = (today + last).contains { $0.weightKg > 0 }
        let todayValue = usesVolume ? today.reduce(0) { $0 + $1.volumeKg } : Double(today.reduce(0) { $0 + $1.reps })
        let lastValue = usesVolume ? last.reduce(0) { $0 + $1.volumeKg } : Double(last.reduce(0) { $0 + $1.reps })
        let format: (Double) -> String = { usesVolume ? Fmt.volume($0, unit) : "\(Int($0)) reps" }
        let ahead = todayValue >= lastValue
        let scale = max(todayValue, lastValue, 1) * 1.06

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(usesVolume ? "Volume" : "Total reps")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(ahead
                     ? (todayValue == lastValue ? "Level with last time" : "Ahead by \(format(todayValue - lastValue))")
                     : "\(format(lastValue - todayValue)) to go")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(ahead ? Theme.up : Theme.inkSoft)
            }
            GeometryReader { geo in
                let width = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.sunken)
                    Capsule()
                        .fill(ahead ? Theme.up : Theme.ink)
                        .frame(width: max(10, width * todayValue / scale))
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Theme.ink)
                        .frame(width: 3, height: 22)
                        .offset(x: width * lastValue / scale - 1.5)
                }
                .frame(height: 22)
            }
            .frame(height: 22)
            .animation(.spring(duration: 0.5, bounce: 0.2), value: todayValue)
            HStack {
                Text("Today \(format(todayValue))")
                Spacer()
                Text("Last time \(format(lastValue))")
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(Theme.inkSoft)
        }
        .padding(16)
        .background(Theme.surface, in: .rect(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Value stepper

struct ValueStepper: View {
    let label: String
    @Binding var value: Double
    let step: Double
    let range: ClosedRange<Double>
    let allowsDecimals: Bool
    var focus: FocusState<LogSetView.Field?>.Binding
    let field: LogSetView.Field

    @State private var text = ""

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Button { nudge(-step) } label: { Image(systemName: "minus") }
                    .buttonStyle(RoundIconButtonStyle(size: 40))
                    .accessibilityLabel("Decrease \(label)")
                TextField("0", text: $text)
                    .font(.stamp(size: 28, .heavy))
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.ink)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .focused(focus, equals: field)
                    #if os(iOS)
                    .keyboardType(allowsDecimals ? .decimalPad : .numberPad)
                    #endif
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(label)
                Button { nudge(step) } label: { Image(systemName: "plus") }
                    .buttonStyle(RoundIconButtonStyle(size: 40))
                    .accessibilityLabel("Increase \(label)")
            }
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
        .background(Theme.ground, in: .rect(cornerRadius: 20, style: .continuous))
        .onAppear { text = Self.plain(value) }
        .onChange(of: value) {
            if focus.wrappedValue != field { text = Self.plain(value) }
        }
        .onChange(of: text) {
            let parsed = Double(text.replacingOccurrences(of: ",", with: "."))
            if let parsed { value = min(max(parsed, range.lowerBound), range.upperBound) }
        }
        .onChange(of: focus.wrappedValue) {
            if focus.wrappedValue != field { text = Self.plain(value) }
        }
        .sensoryFeedback(.selection, trigger: value)
    }

    private func nudge(_ delta: Double) {
        let next = ((value + delta) / step).rounded() * step
        value = min(max(next, range.lowerBound), range.upperBound)
        text = Self.plain(value)
    }

    static func plain(_ value: Double) -> String {
        value.rounded() == value ? String(Int(value)) : String(format: "%g", (value * 100).rounded() / 100)
    }
}

// MARK: - Plate loader

/// One sleeve of the bar, loaded with competition plates for the entered weight.
struct PlateLoaderView: View {
    let total: Double
    let bar: Double
    let unit: WeightUnit

    var body: some View {
        let result = PlateMath.perSide(total: total, bar: bar, unit: unit)
        let plates = result.plates
        let maxHeight: CGFloat = 48

        HStack(spacing: 16) {
            HStack(spacing: 1.5) {
                Rectangle()
                    .fill(Theme.inkFaint)
                    .frame(width: 18, height: 5)
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Theme.inkSoft)
                    .frame(width: 5, height: 18)
                ForEach(Array(plates.enumerated()), id: \.offset) { _, plate in
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .fill(PlateColor.color(tier: plate.tier))
                        .overlay {
                            if plate.tier == 4 {
                                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                    .strokeBorder(Theme.inkFaint, lineWidth: 1)
                            }
                        }
                        .frame(width: PlateColor.thickness(tier: plate.tier), height: maxHeight * PlateColor.height(tier: plate.tier))
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Theme.inkFaint)
                    .frame(width: max(10, 46 - plates.reduce(0) { $0 + PlateColor.thickness(tier: $1.tier) }), height: 9)
            }
            .frame(height: maxHeight)
            .animation(.spring(duration: 0.35, bounce: 0.3), value: plates.map(\.weight))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(summary(plates: plates, remainder: result.remainder))
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                Text("per side, on a \(Fmt.number(bar)) \(unit.label) bar")
                    .font(.caption)
                    .foregroundStyle(Theme.inkSoft)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func summary(plates: [Plate], remainder: Double) -> String {
        if total < bar { return "Lighter than the bar" }
        if plates.isEmpty { return "Empty bar" }
        var text = plates.map { Fmt.number($0.weight) }.joined(separator: " + ")
        if remainder > 0.01 { text += " (+\(Fmt.number(remainder)) unloadable)" }
        return text
    }
}

#Preview {
    NavigationStack {
        LogSetView(exercise: try! DemoData.previewContainer.mainContext.fetch(FetchDescriptor<Exercise>()).first { $0.name == "Bench press" }!, variant: nil)
    }
    .modelContainer(DemoData.previewContainer)
}
