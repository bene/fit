//
//  ExerciseEditorView.swift
//  fit
//

import SwiftUI
import SwiftData

struct ExerciseEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    let exercise: Exercise?
    var onCreate: ((Exercise) -> Void)? = nil
    var onDelete: (() -> Void)? = nil

    private struct VariantDraft: Identifiable {
        let id = UUID()
        var name: String
        var equipment: Equipment
        var existing: ExerciseVariant?
    }

    @State private var name: String
    @State private var groups: [MuscleGroup]
    @State private var notes: String
    @State private var variants: [VariantDraft]
    @State private var confirmDelete = false
    @FocusState private var nameFocused: Bool

    init(exercise: Exercise?, onCreate: ((Exercise) -> Void)? = nil, onDelete: (() -> Void)? = nil) {
        self.exercise = exercise
        self.onCreate = onCreate
        self.onDelete = onDelete
        _name = State(initialValue: exercise?.name ?? "")
        _groups = State(initialValue: exercise?.muscleGroups ?? [])
        _notes = State(initialValue: exercise?.notes ?? "")
        _variants = State(initialValue: exercise?.sortedVariants.map {
            VariantDraft(name: $0.name, equipment: $0.equipment, existing: $0)
        } ?? [])
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    nameField
                    musclesSection
                    variantsSection
                    notesSection
                    if exercise != nil { deleteButton }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .screenBackground()
            .navigationTitle(exercise == nil ? "New exercise" : "Edit exercise")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(exercise == nil ? "Create" : "Save", action: save)
                        .fontWeight(.semibold)
                        .disabled(trimmedName.isEmpty)
                }
            }
            .onAppear {
                if exercise == nil { nameFocused = true }
            }
        }
    }

    // MARK: Sections

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Exercise name", text: $name, axis: .vertical)
                .font(.stamp(.title, .black))
                .foregroundStyle(Theme.ink)
                .focused($nameFocused)
                .submitLabel(.done)
                #if os(iOS)
                .textInputAutocapitalization(.sentences)
                #endif
            Rectangle()
                .fill(nameFocused ? Theme.plateYellow : Theme.line)
                .frame(height: nameFocused ? 3 : 1)
                .animation(.snappy, value: nameFocused)
        }
    }

    private var musclesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Muscles worked", detail: groups.first.map { "Main: \($0.name)" })
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(MuscleGroup.allCases) { group in
                    MuscleChip(group: group, isSelected: groups.contains(group)) {
                        withAnimation(.snappy) {
                            if let index = groups.firstIndex(of: group) {
                                groups.remove(at: index)
                            } else {
                                groups.append(group)
                            }
                        }
                    }
                }
            }
            Text("The first muscle you pick is the main one. Muscles drive the filters and name your workouts.")
                .font(.footnote)
                .foregroundStyle(Theme.inkSoft)
        }
    }

    private var variantsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Variants")
            Text("Each variant keeps its own history, so cable flies never compete with dumbbell flies.")
                .font(.footnote)
                .foregroundStyle(Theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)

            if !variants.isEmpty {
                VStack(spacing: 0) {
                    ForEach($variants) { $draft in
                        HStack(spacing: 12) {
                            Menu {
                                Picker("Equipment", selection: $draft.equipment) {
                                    ForEach(Equipment.allCases) { equipment in
                                        Label(equipment.name, systemImage: equipment.symbol).tag(equipment)
                                    }
                                }
                            } label: {
                                Image(systemName: draft.equipment.symbol)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Theme.ink)
                                    .frame(width: 40, height: 40)
                                    .background(Theme.ground, in: .rect(cornerRadius: 12, style: .continuous))
                            }
                            .accessibilityLabel("Equipment: \(draft.equipment.name)")

                            VStack(alignment: .leading, spacing: 1) {
                                TextField(draft.equipment.name, text: $draft.name)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Theme.ink)
                                Text(draft.equipment.name)
                                    .font(.caption)
                                    .foregroundStyle(Theme.inkSoft)
                            }

                            Button {
                                withAnimation(.snappy) { variants.removeAll { $0.id == draft.id } }
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(Theme.down)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove \(draft.name)")
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        if draft.id != variants.last?.id {
                            Divider().overlay(Theme.line).padding(.leading, 66)
                        }
                    }
                }
                .background(Theme.surface, in: .rect(cornerRadius: 20, style: .continuous))
                .transition(.opacity)
            }

            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(Equipment.allCases.filter { equipment in
                    equipment != .other && !variants.contains { $0.equipment == equipment }
                }) { equipment in
                    Button {
                        withAnimation(.snappy) {
                            variants.append(VariantDraft(name: equipment.name, equipment: equipment))
                        }
                    } label: {
                        Label(equipment.name, systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .overlay(Capsule().strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    withAnimation(.snappy) {
                        variants.append(VariantDraft(name: "", equipment: .other))
                    }
                } label: {
                    Label("Custom", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.tint)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Notes")
            TextField("Seat height, grip, cues", text: $notes, axis: .vertical)
                .lineLimit(3...8)
                .padding(14)
                .background(Theme.surface, in: .rect(cornerRadius: 16, style: .continuous))
        }
    }

    private var deleteButton: some View {
        Button(role: .destructive) {
            confirmDelete = true
        } label: {
            Text("Delete exercise")
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.down)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Theme.down.opacity(0.1), in: .rect(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .confirmationDialog(
            "Delete \(exercise?.name ?? "exercise")?",
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button("Delete exercise and \(exercise?.allSets.count ?? 0) sets", role: .destructive, action: delete)
        } message: {
            Text("Its logged sets are removed from your history too. This can't be undone.")
        }
    }

    // MARK: Actions

    private func save() {
        let target: Exercise
        if let exercise {
            target = exercise
        } else {
            target = Exercise(name: trimmedName)
            context.insert(target)
        }
        target.name = trimmedName
        target.muscleGroups = groups
        target.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)

        let kept = Set(variants.compactMap { $0.existing?.persistentModelID })
        for variant in target.sortedVariants where !kept.contains(variant.persistentModelID) {
            context.delete(variant)
        }
        for (offset, draft) in variants.enumerated() {
            let trimmed = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let variantName = trimmed.isEmpty ? draft.equipment.name : trimmed
            if let existing = draft.existing {
                existing.name = variantName
                existing.equipment = draft.equipment
            } else {
                let variant = ExerciseVariant(name: variantName, equipment: draft.equipment)
                variant.createdAt = Date.now.addingTimeInterval(Double(offset) * 0.001)
                context.insert(variant)
                variant.exercise = target
            }
        }
        try? context.save()
        dismiss()
        if exercise == nil { onCreate?(target) }
    }

    private func delete() {
        guard let exercise else { return }
        let context = context
        dismiss()
        onDelete?()
        // Let the screens showing this exercise close before its data goes away.
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            context.delete(exercise)
            try? context.save()
            WorkoutGrouping.pruneEmptyWorkouts(in: context)
        }
    }
}

#Preview {
    ExerciseEditorView(exercise: nil)
        .modelContainer(DemoData.previewContainer)
}
