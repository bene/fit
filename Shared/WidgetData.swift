//
//  WidgetData.swift
//  fit
//
//  What the app hands to the home screen widgets, and the links they open it with.
//

import Foundation

/// The training log as the app last saved it for the widgets. The widgets compute their
/// cards from it when they render, so streaks and "3 days ago" stay right between saves.
struct ProgressSnapshot: Codable {
    static let appGroup = "group.dev.bene.fit"
    static let currentVersion = 1

    var version = currentVersion
    var unit: WeightUnit
    var log: TrainingLog

    /// Inside the container the app and the widgets share; nil without the App Group entitlement.
    static var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appending(path: "progress.json")
    }

    static func load() -> ProgressSnapshot? {
        guard let url = fileURL, let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(ProgressSnapshot.self, from: data),
              snapshot.version == currentVersion else { return nil }
        return snapshot
    }

    /// Sorted keys, so an unchanged history encodes to the same bytes.
    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(self)
    }
}

/// Links from a widget into the app: `fit://today`, `fit://progress`, `fit://lift?id=…`.
enum DeepLink: Equatable {
    /// The Today tab, with the workout in progress. Where the Live Activity goes.
    case today
    case progress
    /// An exercise and variant, by `TrainingLog.Lift.id`.
    case lift(String)

    static let scheme = "fit"

    var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        switch self {
        case .today:
            components.host = "today"
        case .progress:
            components.host = "progress"
        case let .lift(id):
            components.host = "lift"
            components.queryItems = [URLQueryItem(name: "id", value: id)]
        }
        return components.url ?? URL(string: "\(Self.scheme)://progress")!
    }

    init?(url: URL) {
        guard url.scheme == Self.scheme else { return nil }
        switch url.host() {
        case "today":
            self = .today
        case "progress":
            self = .progress
        case "lift":
            let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "id" }?.value
            guard let id, !id.isEmpty else { return nil }
            self = .lift(id)
        default:
            return nil
        }
    }

    /// The lift's exercise, or the Progress tab for things that aren't about one lift.
    static func about(_ liftID: String?) -> DeepLink {
        liftID.map { .lift($0) } ?? .progress
    }
}
