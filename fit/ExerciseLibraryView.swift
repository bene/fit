//
//  ExerciseLibraryView.swift
//  fit
//

import SwiftUI
import SwiftData

struct ExerciseLibraryView: View {
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .kg

    @State private var path: [Route] = []
    @State private var filter: Set<MuscleGroup> = []
    @State private var search = ""
    @State private var showEditor = false

    var body: some View {
        NavigationStack(path: $path) {
            let filtered = ExerciseFilter.apply(exercises, groups: filter, search: search)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Exercises")
                            .font(.stamp(.largeTitle))
                            .foregroundStyle(Theme.ink)
                        Text(countLine(filtered.count))
                            .foregroundStyle(Theme.inkSoft)
                            .contentTransition(.numericText())
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)

                    if !exercises.isEmpty {
                        MuscleFilterBar(selection: $filter, available: ExerciseFilter.groupsInUse(exercises))
                    }

                    ExerciseList(exercises: filtered, unit: unit, emptyText: emptyText) { exercise in
                        path.append(.exercise(exercise))
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.bottom, 32)
            }
            .screenBackground()
            .searchable(text: $search, prompt: "Find an exercise")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showEditor = true
                    } label: {
                        Label("New exercise", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showEditor) {
                ExerciseEditorView(exercise: nil)
            }
            .appRoutes()
            .onAppear(perform: applyDebugLaunch)
        }
    }

    private func countLine(_ shown: Int) -> String {
        if exercises.isEmpty { return "Your own list, built as you train" }
        if shown == exercises.count { return "\(exercises.count) in your list" }
        return "\(shown) of \(exercises.count) shown"
    }

    private var emptyText: String {
        if exercises.isEmpty { return "Tap + to add your first exercise. Name it, tag the muscles it works, and add variants like cable or dumbbell." }
        return "No exercises match. Clear the filter or try another name."
    }

    private func applyDebugLaunch() {
        switch DebugLaunch.screen {
        case "detail":
            if path.isEmpty, let bench = exercises.first(where: { $0.name == "Bench press" }) { path = [.exercise(bench)] }
        case "editor":
            showEditor = true
        default:
            break
        }
    }
}

enum ExerciseFilter {
    static func apply(_ exercises: [Exercise], groups: Set<MuscleGroup>, search: String) -> [Exercise] {
        let query = search.trimmingCharacters(in: .whitespaces)
        return exercises.filter { exercise in
            let groupMatch = groups.isEmpty || !groups.isDisjoint(with: exercise.muscleGroups)
            let textMatch = query.isEmpty
                || exercise.name.localizedStandardContains(query)
                || exercise.sortedVariants.contains { $0.name.localizedStandardContains(query) }
            return groupMatch && textMatch
        }
    }

    /// Only offer filters that would match something, in canonical order.
    static func groupsInUse(_ exercises: [Exercise]) -> [MuscleGroup] {
        let used = Set(exercises.flatMap(\.muscleGroups))
        return MuscleGroup.allCases.filter(used.contains)
    }
}

/// Exercise rows on one surface, separated by hairlines.
struct ExerciseList: View {
    let exercises: [Exercise]
    let unit: WeightUnit
    let emptyText: String
    let onSelect: (Exercise) -> Void

    var body: some View {
        if exercises.isEmpty {
            Text(emptyText)
                .font(.subheadline)
                .foregroundStyle(Theme.inkSoft)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
                .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
        } else {
            LazyVStack(spacing: 0) {
                ForEach(Array(exercises.enumerated()), id: \.element.persistentModelID) { index, exercise in
                    Button { onSelect(exercise) } label: {
                        ExerciseRow(exercise: exercise, unit: unit)
                    }
                    .buttonStyle(.plain)
                    if index < exercises.count - 1 {
                        Divider().overlay(Theme.line).padding(.leading, 34)
                    }
                }
            }
            .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
        }
    }
}

struct ExerciseRow: View {
    let exercise: Exercise
    let unit: WeightUnit

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 2) {
                ForEach(exercise.muscleGroups.prefix(3)) { group in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(group.color)
                        .frame(width: 6, height: group == exercise.primaryGroup ? 22 : 9)
                }
                if exercise.muscleGroups.isEmpty {
                    RoundedRectangle(cornerRadius: 2).fill(Theme.line).frame(width: 6, height: 22)
                }
            }
            .padding(.top, 3)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(exercise.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Text(exercise.lastPerformed.map { Fmt.daysAgo($0) } ?? "New")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                }
                if !exercise.muscleGroups.isEmpty {
                    Text(exercise.muscleGroups.map(\.name).formatted(.list(type: .and)))
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                }
                if !exercise.sortedVariants.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(exercise.sortedVariants.prefix(4)) { variant in
                            Label(variant.name, systemImage: variant.equipment.symbol)
                                .labelStyle(VariantPillStyle())
                        }
                        if exercise.sortedVariants.count > 4 {
                            Text("+\(exercise.sortedVariants.count - 4)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.inkSoft)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .contentShape(.rect)
    }
}

struct VariantPillStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.imageScale(.small)
            configuration.title
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(Theme.ink.opacity(0.75))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Theme.ground, in: .capsule)
        .lineLimit(1)
    }
}

// MARK: - Picker

/// Sheet for choosing what to log next. New exercises created here open straight into logging.
struct ExercisePicker: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .kg

    @State private var filter: Set<MuscleGroup> = []
    @State private var search = ""
    @State private var showEditor = false

    let onPick: (Exercise) -> Void

    var body: some View {
        NavigationStack {
            let filtered = ExerciseFilter.apply(exercises, groups: filter, search: search)
                .sorted { ($0.lastPerformed ?? .distantPast) > ($1.lastPerformed ?? .distantPast) }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    MuscleFilterBar(selection: $filter, available: ExerciseFilter.groupsInUse(exercises))
                    ExerciseList(exercises: filtered, unit: unit, emptyText: "No exercises match. Create one with the button above.") { exercise in
                        onPick(exercise)
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.vertical, 12)
            }
            .screenBackground()
            .navigationTitle("Log a set")
            .inlineNavigationTitle()
            .searchable(text: $search, prompt: "Find an exercise")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showEditor = true
                    } label: {
                        Label("New exercise", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showEditor) {
                ExerciseEditorView(exercise: nil) { created in
                    onPick(created)
                }
            }
        }
        .presentationDetents([.large])
    }
}

#Preview {
    ExerciseLibraryView()
        .modelContainer(DemoData.previewContainer)
}
