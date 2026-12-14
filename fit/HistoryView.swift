//
//  HistoryView.swift
//  fit
//

import SwiftUI
import SwiftData

struct HistoryView: View {
    @Query(sort: \Workout.startedAt, order: .reverse) private var workouts: [Workout]
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .kg
    @State private var path: [Route] = []

    private struct Week: Identifiable {
        let start: Date
        var workouts: [Workout]
        var id: Date { start }
    }

    var body: some View {
        NavigationStack(path: $path) {
            let nonEmpty = workouts.filter { !$0.sortedSets.isEmpty }
            let weeks = group(nonEmpty)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("History")
                            .font(.stamp(.largeTitle))
                            .foregroundStyle(Theme.ink)
                        Text(summary(nonEmpty))
                            .foregroundStyle(Theme.inkSoft)
                    }
                    .padding(.top, 8)

                    if nonEmpty.isEmpty {
                        Text("Your workouts appear here after you log a set. Sets logged close together are grouped into one workout, named after the muscles you trained.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkSoft)
                            .padding(20)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
                    }

                    ForEach(weeks) { week in
                        VStack(alignment: .leading, spacing: 10) {
                            SectionTitle(
                                title: label(for: week.start),
                                detail: "\(week.workouts.count) \(week.workouts.count == 1 ? "workout" : "workouts"), \(Fmt.volume(week.workouts.reduce(0) { $0 + $1.totalVolumeKg }, unit))"
                            )
                            VStack(spacing: 0) {
                                ForEach(Array(week.workouts.enumerated()), id: \.element.persistentModelID) { index, workout in
                                    NavigationLink(value: Route.workout(workout)) {
                                        WorkoutRow(workout: workout, unit: unit)
                                    }
                                    .buttonStyle(.plain)
                                    if index < week.workouts.count - 1 {
                                        Divider().overlay(Theme.line).padding(.leading, 76)
                                    }
                                }
                            }
                            .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .screenBackground()
            .appRoutes()
            .onAppear {
                if DebugLaunch.screen == "workout", path.isEmpty, let first = nonEmpty.dropFirst().first {
                    path = [.workout(first)]
                }
            }
        }
    }

    private func group(_ workouts: [Workout]) -> [Week] {
        let cal = Calendar.current
        var weeks: [Week] = []
        for workout in workouts {
            let start = cal.dateInterval(of: .weekOfYear, for: workout.startedAt)?.start ?? workout.startedAt
            if weeks.last?.start == start {
                weeks[weeks.count - 1].workouts.append(workout)
            } else {
                weeks.append(Week(start: start, workouts: [workout]))
            }
        }
        return weeks
    }

    private func label(for weekStart: Date) -> String {
        let cal = Calendar.current
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: .now)?.start
        if weekStart == thisWeek { return "This week" }
        if let thisWeek, let last = cal.date(byAdding: .weekOfYear, value: -1, to: thisWeek), weekStart == last { return "Last week" }
        let end = cal.date(byAdding: .day, value: 6, to: weekStart) ?? weekStart
        return (weekStart..<end).formatted(.interval.day().month(.abbreviated))
    }

    private func summary(_ workouts: [Workout]) -> String {
        guard !workouts.isEmpty else { return "Nothing logged yet" }
        let monthAgo = Calendar.current.date(byAdding: .day, value: -30, to: .now) ?? .now
        let recent = workouts.filter { $0.startedAt >= monthAgo }
        return "\(recent.count) \(recent.count == 1 ? "workout" : "workouts") in the last 30 days"
    }
}

struct WorkoutRow: View {
    let workout: Workout
    let unit: WeightUnit

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                Text(workout.startedAt.formatted(.dateTime.day()))
                    .font(.stamp(.title2, .black))
                    .foregroundStyle(Theme.ink)
                Text(workout.startedAt.formatted(.dateTime.weekday(.abbreviated)))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
            }
            .frame(width: 46)

            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline) {
                    Text(workout.title)
                        .font(.body.weight(.bold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    if WorkoutGrouping.isActive(workout) {
                        Text("In progress")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Theme.onYellow)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Theme.plateYellow, in: .capsule)
                    }
                }
                Text("\(workout.blocks.count) exercises, \(workout.sortedSets.count) sets, \(Fmt.duration(workout.duration))")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
                PlateStripe(groups: workout.muscleBreakdown.map(\.group), height: 5)
                    .frame(maxWidth: 180, alignment: .leading)
            }
        }
        .padding(14)
        .contentShape(.rect)
    }
}

// MARK: - Workout detail

struct WorkoutDetailView: View {
    @Bindable var workout: Workout

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .kg

    @State private var renaming = false
    @State private var renameText = ""
    @State private var confirmDelete = false

    var body: some View {
        Group {
            if workout.isDeleted || workout.modelContext == nil {
                ContentUnavailableView("Workout deleted", systemImage: "trash")
            } else {
                content
            }
        }
        .screenBackground()
        .inlineNavigationTitle()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button {
                        renameText = workout.customTitle.isEmpty ? workout.autoTitle : workout.customTitle
                        renaming = true
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Label("Delete workout", systemImage: "trash")
                    }
                } label: {
                    Label("More", systemImage: "ellipsis")
                }
            }
        }
        .alert("Rename workout", isPresented: $renaming) {
            TextField("Name", text: $renameText)
            Button("Save") {
                let trimmed = renameText.trimmingCharacters(in: .whitespaces)
                workout.customTitle = trimmed == workout.autoTitle ? "" : trimmed
            }
            if !workout.customTitle.isEmpty {
                Button("Use automatic name") { workout.customTitle = "" }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Leave it as is to keep naming it after the muscles you trained.")
        }
        .confirmationDialog("Delete this workout?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete workout and \(workout.sortedSets.count) sets", role: .destructive) {
                let context = context
                let workout = workout
                dismiss()
                Task {
                    try? await Task.sleep(for: .milliseconds(500))
                    context.delete(workout)
                    try? context.save()
                }
            }
        } message: {
            Text("Its sets are removed from each exercise's history. This can't be undone.")
        }
    }

    private var content: some View {
        let active = WorkoutGrouping.isActive(workout)
        return ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(timeLine)
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkSoft)
                    Text(workout.title)
                        .font(.stamp(.largeTitle))
                        .foregroundStyle(Theme.ink)
                }
                .padding(.top, 4)

                HStack(alignment: .top, spacing: 0) {
                    stat(Fmt.duration(workout.duration), "Duration")
                    stat("\(workout.sortedSets.count)", "Sets")
                    stat(Fmt.volume(workout.totalVolumeKg, unit), "Volume")
                }

                MuscleBalance(breakdown: workout.muscleBreakdown)

                ForEach(workout.blocks) { block in
                    blockCard(block)
                }

                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(title: "Notes")
                    TextField("How did it feel?", text: $workout.notes, axis: .vertical)
                        .lineLimit(2...8)
                        .padding(14)
                        .background(Theme.surface, in: .rect(cornerRadius: 16, style: .continuous))
                }

                if active {
                    Button("Finish workout") {
                        workout.isFinished = true
                    }
                    .buttonStyle(.plate)
                } else if workout.isFinished, Date.now.timeIntervalSince(workout.endedAt) <= WorkoutGrouping.gap {
                    Button("Resume workout") {
                        workout.isFinished = false
                    }
                    .buttonStyle(.plate)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
    }

    private var timeLine: String {
        let day = workout.startedAt.formatted(.dateTime.weekday(.wide).day().month(.wide))
        let start = workout.startedAt.formatted(date: .omitted, time: .shortened)
        let end = workout.endedAt.formatted(date: .omitted, time: .shortened)
        return "\(day), \(start) to \(end)"
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.stamp(.title3, .heavy))
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func blockCard(_ block: ExerciseBlock) -> some View {
        let top = block.topSet
        return VStack(alignment: .leading, spacing: 0) {
            NavigationLink(value: Route.log(block.exercise, block.variant)) {
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(block.exercise.primaryGroup?.color ?? Theme.inkFaint)
                        .frame(width: 6, height: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(block.exercise.name)
                            .font(.body.weight(.bold))
                            .foregroundStyle(Theme.ink)
                        if let variant = block.variant {
                            Text(variant.name)
                                .font(.footnote)
                                .foregroundStyle(Theme.inkSoft)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.inkFaint)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            ForEach(Array(block.sets.enumerated()), id: \.element.persistentModelID) { index, set in
                HStack {
                    Text("\(index + 1)")
                        .font(.stamp(.footnote, .heavy))
                        .foregroundStyle(Theme.inkFaint)
                        .frame(width: 24, alignment: .leading)
                    Text(Fmt.set(set, unit))
                        .font(.body.weight(set == top ? .bold : .regular).monospacedDigit())
                        .foregroundStyle(Theme.ink)
                    if set == top {
                        Text("Top set")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Theme.onYellow)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Theme.plateYellow, in: .capsule)
                    }
                    Spacer()
                    Text(set.timestamp.formatted(date: .omitted, time: .shortened))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Theme.inkFaint)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .contentShape(.rect)
                .contextMenu {
                    Button(role: .destructive) {
                        withAnimation { WorkoutGrouping.delete(set, in: context) }
                    } label: {
                        Label("Delete set", systemImage: "trash")
                    }
                }
            }
            .padding(.bottom, 6)
        }
        .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
    }
}

/// Share of the session per muscle group: one stacked bar, labelled underneath.
struct MuscleBalance: View {
    let breakdown: [(group: MuscleGroup, weight: Double)]

    var body: some View {
        let total = max(breakdown.reduce(0) { $0 + $1.weight }, 0.0001)
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geo in
                let spacing: CGFloat = 2
                let available = geo.size.width - spacing * CGFloat(max(breakdown.count - 1, 0))
                HStack(spacing: spacing) {
                    ForEach(breakdown, id: \.group) { item in
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(item.group.color)
                            .frame(width: max(4, available * item.weight / total))
                    }
                }
            }
            .frame(height: 14)

            FlowLayout(spacing: 12, lineSpacing: 6) {
                ForEach(breakdown, id: \.group) { item in
                    HStack(spacing: 5) {
                        Circle().fill(item.group.color).frame(width: 8, height: 8)
                        Text("\(item.group.name) \(Int((item.weight / total * 100).rounded()))%")
                            .font(.caption.weight(.medium).monospacedDigit())
                            .foregroundStyle(Theme.inkSoft)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    HistoryView()
        .modelContainer(DemoData.previewContainer)
}
