//
//  FitWidgets.swift
//  fitWidgets
//
//  Home screen widgets, one for each card on the Progress tab, and the Live Activity
//  for a workout in progress.
//

import SwiftUI
import WidgetKit

@main
struct FitWidgets: WidgetBundle {
    var body: some Widget {
        OverviewWidget()
        HighlightsWidget()
        WeeklyTrainingWidget()
        MuscleLoadWidget()
        RecordsWidget()
        TrendsWidget()
        WorkoutActivityWidget()
    }
}
