# fit

A strength-training log that puts last session's numbers next to this one, so every set is a chance to beat last time.

<p align="center">
  <img src="AppStore/Screenshots/01-log.png" width="115" alt="Log a set against last session">
  <img src="AppStore/Screenshots/02-progress.png" width="115" alt="Progress overview and highlights">
  <img src="AppStore/Screenshots/03-detail.png" width="115" alt="Exercise stats and progress chart">
  <img src="AppStore/Screenshots/04-today.png" width="115" alt="Today: the workout in progress">
  <img src="AppStore/Screenshots/05-history.png" width="115" alt="History, week by week">
  <img src="AppStore/Screenshots/06-workout.png" width="115" alt="Workout detail with muscle breakdown">
  <img src="AppStore/Screenshots/07-library.png" width="115" alt="Exercise library">
</p>

## Features

- **Set by set against last time.** While logging, each set sits beside the same set from your previous session, with the difference in weight and a trophy for a new best.
- **Plate calculator.** Shows which plates go on each side of the bar, for 20, 15 or 10 kg bars (or the pound equivalents).
- **Workouts that build themselves.** Sets logged close together join one workout. After a break you choose (1 to 6 hours), the next set starts a new workout. Each workout is named after what you trained, such as "Back & Biceps", "Legs" or "Full body", and gets a muscle-group breakdown.
- **Today at a glance.** The workout in progress, a rest timer, and suggestions for what to lift next, based on what you usually pair with today's exercises.
- **On the lock screen.** While a workout is running, a Live Activity on the lock screen, in the Dynamic Island and on Apple Watch shows what you're training, the rest timer, your sets and weight lifted so far, and your last set. Finish the workout and it shows a summary for 15 minutes.
- **Progress tab.** Workouts, sets, volume and new records over 4 weeks, 12 weeks, 6 months or a year, compared with the period before. Highlights call out lifts that are climbing or have stalled, muscles that are overdue and changes in how often you train. Also: weekly training charts, sets per muscle each week, records and strength trends.
- **Every lift.** Best set, estimated 1 rep max (Epley), monthly gain, records, a chart across sessions and a rep-max table for every exercise.
- **Variants.** One exercise can have several variants (barbell, dumbbell, cable and so on). Each variant keeps its own history.
- **History.** Workouts grouped by week, with total volume and muscle-group stripes.
- **Kilograms or pounds.** Switching units converts your whole history.
- **iCloud sync.** Data is stored with SwiftData and synced through CloudKit.

## Requirements

- Xcode 27.2
- iOS, iPadOS, macOS or visionOS 27.2

## Getting started

Open `fit.xcodeproj` and run the `fit` scheme. To build for a device, set your own development team and an iCloud container in Signing & Capabilities.

### Demo data

Debug builds accept launch arguments (Product › Scheme › Edit Scheme › Arguments):

| Argument | Effect |
|---|---|
| `-demo` | Starts with 12 weeks of sample training history, including a workout in progress, in a throwaway in-memory store. |
| `-screen <name>` | Opens a screen directly: `log`, `progress`, `library`, `detail`, `editor`, `history` or `workout`. |

## Project layout

```
fit/
  fitApp.swift              App entry, SwiftData container, demo seeding
  ContentView.swift         Tabs (Today, Progress, Exercises, History) and navigation routes
  Models.swift              Exercise, ExerciseVariant, SetEntry, Workout
  Logic.swift               Units, formatting, workout grouping, history queries, plate math
  Theme.swift               Colors, type, buttons, muscle chips
  TodayView.swift           Today tab
  ProgressScreen.swift      Progress tab
  Analytics.swift           Progress report: ranges, records, highlights, trends
  LogSetView.swift          Logging screen with last-session comparison and plate calculator
  ExerciseLibraryView.swift Exercise list with muscle filters
  ExerciseDetailView.swift  Per-exercise progress and sessions
  ExerciseEditorView.swift  Create and edit exercises and variants
  HistoryView.swift         History tab and workout detail
  SettingsView.swift        Units, bar weight, workout grouping
  DemoData.swift            Sample history for previews and -demo
Scripts/
  make-app-icon.swift       Renders the app icon set
  AppStoreScreenshots/      Captures and composes the App Store screenshots
AppStore/Screenshots/       App Store screenshots (6.9", 1320 × 2868)
```

## Design

The look is called "chalk and iron": a cool chalk-grey background, deep steel ink, and the colors of competition bumper plates (red 25, blue 20, yellow 15, green 10) as the only saturated colors. Yellow is reserved for the single main action on a screen. Headlines use SF Pro at expanded width and black weight, like the numbers stamped into iron plates.

## Scripts

Regenerate the app icon:

```sh
swift Scripts/make-app-icon.swift
```

Regenerate the App Store screenshots. This builds the app, captures demo screens on an iPhone Pro Max simulator, and writes the composed images to `AppStore/Screenshots`:

```sh
Scripts/AppStoreScreenshots/make.sh [simulator-udid]
```

Headlines and captions are listed at the top of `Scripts/AppStoreScreenshots/compose.swift`.
