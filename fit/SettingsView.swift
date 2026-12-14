//
//  SettingsView.swift
//  fit
//

import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.unit) private var unit: WeightUnit = .kg
    @AppStorage(SettingsKey.groupingGapHours) private var gapHours: Double = 3
    @AppStorage(SettingsKey.barWeightKg) private var barWeightKg: Double = 20

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Weight unit", selection: $unit) {
                        Text("Kilograms").tag(WeightUnit.kg)
                        Text("Pounds").tag(WeightUnit.lb)
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Theme.surface)
                } header: {
                    Text("Units")
                } footer: {
                    Text("Changes how weights are shown. Your history converts automatically.")
                }

                Section {
                    Picker("Barbell", selection: $barWeightKg) {
                        Text(barLabel(20)).tag(20.0)
                        Text(barLabel(15)).tag(15.0)
                        Text(barLabel(10)).tag(10.0)
                    }
                    .listRowBackground(Theme.surface)
                } header: {
                    Text("Plate calculator")
                } footer: {
                    Text("The bar weight used to work out which plates go on each side.")
                }

                Section {
                    Picker("New workout after", selection: $gapHours) {
                        Text("1 hour").tag(1.0)
                        Text("2 hours").tag(2.0)
                        Text("3 hours").tag(3.0)
                        Text("4 hours").tag(4.0)
                        Text("6 hours").tag(6.0)
                    }
                    .listRowBackground(Theme.surface)
                } header: {
                    Text("Workout grouping")
                } footer: {
                    Text("Sets logged within this time of your previous set join the same workout. After a longer break, your next set starts a new one. You can also finish a workout yourself from the Today tab.")
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Settings")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func barLabel(_ kg: Double) -> String {
        "\(Fmt.number(PlateMath.barWeight(kg: kg, in: unit))) \(unit.label)"
    }
}

#Preview {
    SettingsView()
}
