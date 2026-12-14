//
//  TodayView.swift
//  fit
//

import SwiftUI
import SwiftData

struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Workout.endedAt, order: .reverse) private var workouts: [Workout]
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .kg

    @State private var path: [Route] = []
    @State private var showPicker = false
    @State private var showNewExercise = false
    @State private var showSettings = false

    var body: some View {
        NavigationStack(path: $path) {
            TimelineView(.periodic(from: .now, by: 30)) { timeline in
                let active = workouts.first { WorkoutGrouping.isActive($0, at: timeline.date) }
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        header(now: timeline.date, active: active)

                        if exercises.isEmpty {
                            WeekStrip(workouts: workouts, now: timeline.date)
                            emptyState
                        } else if let active {
                            // Mid-workout: the session and the next action come first.
                            ActiveWorkoutCard(workout: active, unit: unit)
                            logButton(active: true)
                            recent(excluding: active)
                            WeekStrip(workouts: workouts, now: timeline.date)
                        } else {
                            WeekStrip(workouts: workouts, now: timeline.date)
                            logButton(active: false)
                            recent(excluding: nil)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 32)
                }
            }
            .screenBackground()
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showSettings = true
                    } label: {
                        Label("Settings", systemImage: "slider.horizontal.3")
                    }
                }
            }
            .sheet(isPresented: $showPicker) {
                ExercisePicker { exercise in
                    showPicker = false
                    path.append(.log(exercise, nil))
                }
            }
            .sheet(isPresented: $showNewExercise) {
                ExerciseEditorView(exercise: nil)
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .appRoutes()
            .onAppear(perform: applyDebugLaunch)
        }
    }

    // MARK: Header

    private func header(now: Date, active: Workout?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(now.formatted(.dateTime.weekday(.wide)))
                .font(.stamp(.largeTitle))
                .foregroundStyle(Theme.ink)
            Text(subtitle(now: now, active: active))
                .font(.body)
                .foregroundStyle(Theme.inkSoft)
        }
        .padding(.top, 8)
    }

    private func subtitle(now: Date, active: Workout?) -> String {
        let date = now.formatted(.dateTime.day().month(.wide))
        if active != nil { return "\(date), workout in progress" }
        guard let last = workouts.first(where: { !$0.sortedSets.isEmpty }) else { return date }
        let gap = Fmt.daysAgo(last.endedAt, now: now)
        return gap == "Today" ? "\(date), trained already" : "\(date). Last trained: \(gap.lowercased())"
    }

    private func logButton(active: Bool) -> some View {
        Button {
            showPicker = true
        } label: {
            Label(active ? "Log a set" : "Start with an exercise", systemImage: "plus")
        }
        .buttonStyle(.plate)
    }

    // MARK: Recent

    @ViewBuilder
    private func recent(excluding active: Workout?) -> some View {
        let inActive = Set(active?.sortedSets.compactMap { $0.exercise?.persistentModelID } ?? [])
        let partners = companionScores(for: inActive, excluding: active)
        let items = exercises
            .filter { !inActive.contains($0.persistentModelID) }
            .sorted { a, b in
                // Mid-workout, favour exercises you usually pair with today's; then recency.
                let sa = partners[a.persistentModelID, default: 0], sb = partners[b.persistentModelID, default: 0]
                if sa != sb { return sa > sb }
                return (a.lastPerformed ?? .distantPast) > (b.lastPerformed ?? .distantPast)
            }
            .prefix(6)

        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: active == nil ? "Pick up where you left off" : "Up next")
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.persistentModelID) { index, exercise in
                        NavigationLink(value: Route.log(exercise, nil)) {
                            QuickExerciseRow(exercise: exercise, unit: unit)
                        }
                        .buttonStyle(.plain)
                        if index < items.count - 1 {
                            Divider().overlay(Theme.line).padding(.leading, 20)
                        }
                    }
                }
                .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
            }
        }
    }

    /// How often each exercise shared a past workout with the exercises done so far today.
    private func companionScores(for current: Set<PersistentIdentifier>, excluding active: Workout?) -> [PersistentIdentifier: Int] {
        guard !current.isEmpty else { return [:] }
        var scores: [PersistentIdentifier: Int] = [:]
        for workout in workouts.prefix(40) where workout != active {
            let ids = Set(workout.sortedSets.compactMap { $0.exercise?.persistentModelID })
            guard !ids.isDisjoint(with: current) else { continue }
            for id in ids.subtracting(current) { scores[id, default: 0] += 1 }
        }
        return scores
    }

    // MARK: Empty

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 16) {
            PlateStripe(groups: [.chest, .back, .shoulders, .quads], height: 10)
                .frame(width: 120)
            Text("Build your exercise list")
                .font(.stamp(.title2, .heavy))
                .foregroundStyle(Theme.ink)
            Text("Add the exercises you train, tag the muscles they work, and note the ways you do them, like cable or dumbbell. Logging a set then takes two taps, and your sets group into workouts on their own.")
                .font(.body)
                .foregroundStyle(Theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                showNewExercise = true
            } label: {
                Label("Create your first exercise", systemImage: "plus")
            }
            .buttonStyle(.plate)
            .padding(.top, 4)
        }
        .padding(22)
        .background(Theme.surface, in: .rect(cornerRadius: 24, style: .continuous))
    }

    private func applyDebugLaunch() {
        guard path.isEmpty, DebugLaunch.screen == "log",
              let bench = exercises.first(where: { $0.name == "Bench press" }) else { return }
        path = [.log(bench, nil)]
    }
}

// MARK: - Week strip

/// The current week as seven pegs; each workout day stacks a plate per muscle group trained.
struct WeekStrip: View {
    let workouts: [Workout]
    let now: Date

    var body: some View {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? cal.startOfDay(for: now)
        let days = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }

        HStack(alignment: .bottom, spacing: 0) {
            ForEach(days, id: \.self) { day in
                let groups = groupsTrained(on: day)
                let isToday = cal.isDate(day, inSameDayAs: now)
                VStack(spacing: 8) {
                    VStack(spacing: 2) {
                        Spacer(minLength: 0)
                        if groups.isEmpty {
                            Capsule()
                                .fill(Theme.line)
                                .frame(width: 4, height: 14)
                        } else {
                            ForEach(groups.prefix(6).reversed()) { group in
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .fill(group.color)
                                    .frame(width: 26, height: 7)
                            }
                        }
                    }
                    .frame(height: 44)

                    Text(day.formatted(.dateTime.weekday(.narrow)))
                        .font(.caption.weight(isToday ? .heavy : .medium))
                        .foregroundStyle(isToday ? Theme.ink : Theme.inkSoft)
                        .frame(width: 26, height: 22)
                        .background {
                            if isToday { Capsule().fill(Theme.plateYellow) }
                        }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(day.formatted(.dateTime.weekday(.wide)))
                .accessibilityValue(groups.isEmpty ? "Rest day" : groups.map(\.name).formatted(.list(type: .and)))
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
    }

    private func groupsTrained(on day: Date) -> [MuscleGroup] {
        let cal = Calendar.current
        var score: [MuscleGroup: Double] = [:]
        for workout in workouts where cal.isDate(workout.startedAt, inSameDayAs: day) {
            for item in workout.muscleBreakdown { score[item.group, default: 0] += item.weight }
        }
        return score.sorted { $0.value > $1.value }.map(\.key)
    }
}

// MARK: - Active workout

struct ActiveWorkoutCard: View {
    @Environment(\.modelContext) private var context
    let workout: Workout
    let unit: WeightUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                HStack(spacing: 6) {
                    Circle().fill(Theme.plateYellow).frame(width: 8, height: 8)
                    Text("In progress since \(workout.startedAt.formatted(date: .omitted, time: .shortened))")
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.onInk.opacity(0.7))
                Spacer()
                RestTimer(since: workout.endedAt)
            }

            Text(workout.title)
                .font(.stamp(.title, .black))
                .foregroundStyle(Theme.onInk)
                .contentTransition(.opacity)

            PlateStripe(groups: workout.muscleBreakdown.map(\.group), height: 6)

            HStack(spacing: 0) {
                stat("\(workout.sortedSets.count)", "sets")
                stat(Fmt.volume(workout.totalVolumeKg, unit), "lifted")
                stat("\(workout.blocks.count)", workout.blocks.count == 1 ? "exercise" : "exercises")
            }

            VStack(spacing: 0) {
                ForEach(workout.blocks) { block in
                    NavigationLink(value: Route.log(block.exercise, block.variant)) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(block.exercise.name)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Theme.onInk)
                                if let variant = block.variant {
                                    Text(variant.name)
                                        .font(.footnote)
                                        .foregroundStyle(Theme.onInk.opacity(0.6))
                                }
                            }
                            Spacer()
                            Text("\(block.sets.count) \(block.sets.count == 1 ? "set" : "sets"), top \(block.topSet.map { Fmt.set($0, unit) } ?? "")")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(Theme.onInk.opacity(0.75))
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Theme.onInk.opacity(0.35))
                        }
                        .padding(.vertical, 10)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack {
                NavigationLink(value: Route.workout(workout)) {
                    Text("Details")
                }
                Spacer()
                Button("Finish workout") {
                    withAnimation(.snappy) {
                        workout.isFinished = true
                        try? context.save()
                    }
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.plateYellow)
            .buttonStyle(.plain)
        }
        .padding(20)
        .environment(\.colorScheme, .dark)
        .background(Theme.inkCard, in: .rect(cornerRadius: 26, style: .continuous))
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.stamp(.title3, .heavy))
                .foregroundStyle(Theme.onInk)
                .monospacedDigit()
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.onInk.opacity(0.6))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Time since the last logged set, ticking every second.
struct RestTimer: View {
    let since: Date
    var onInk = true

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let elapsed = timeline.date.timeIntervalSince(since)
            HStack(spacing: 5) {
                Image(systemName: "timer")
                Text("Rest \(Fmt.clock(elapsed))")
                    .monospacedDigit()
            }
            .font(.footnote.weight(.bold))
            .foregroundStyle(onInk ? Theme.onInk : Theme.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background((onInk ? Theme.onInk : Theme.ink).opacity(0.12), in: .capsule)
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - Quick row

struct QuickExerciseRow: View {
    let exercise: Exercise
    let unit: WeightUnit

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(exercise.primaryGroup?.color ?? Theme.inkFaint)
                .frame(width: 6, height: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(exercise.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Text(lastLine)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(1)
            }
            Spacer()
            Image(systemName: "plus.circle.fill")
                .font(.title2)
                .symbolRenderingMode(.palette)
                .foregroundStyle(Theme.onYellow, Theme.plateYellow)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(.rect)
    }

    private var lastLine: String {
        guard let last = exercise.allSets.max(by: { $0.timestamp < $1.timestamp }) else { return "Not logged yet" }
        var parts = [Fmt.daysAgo(last.timestamp)]
        if let variant = last.variant { parts.append(variant.name.lowercased()) }
        let session = last.workout.map { workout in workout.sortedSets.filter { $0.exercise == exercise && $0.variant == last.variant } } ?? [last]
        if let top = session.max(by: { $0.estimatedOneRepMax < $1.estimatedOneRepMax }) {
            parts.append("top \(Fmt.set(top, unit))")
        }
        return parts.joined(separator: ", ")
    }
}

#Preview {
    TodayView()
        .modelContainer(DemoData.previewContainer)
}
