import Foundation
import SwiftData

/// The current on-device store. Adds full season episodes for the calendar and notifications,
/// and a per-show switch for episode alerts.
///
/// To change stored properties, freeze this schema like `SchemaV1`, add a `SchemaV3`, and add a
/// migration stage to `TrackerMigrationPlan`.
public enum SchemaV2: VersionedSchema {
    public static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }

    public static var models: [any PersistentModel.Type] { [TrackedShow.self] }

    @Model
    public final class TrackedShow {
        /// The TVmaze identifier of the show.
        @Attribute(.unique) public private(set) var showID: Int
        public var name: String
        private var watchStatusRawValue: String
        public private(set) var statusChangedAt: Date
        public private(set) var addedAt: Date

        public var platformName: String?
        private var platformKindRawValue: String?
        /// A platform chosen by the user, which takes precedence over the catalog's.
        public var customPlatformName: String?

        private var runStatusRawValue: String
        public var premieredYear: Int?
        public var genres: [String]
        public var summary: String?
        public var posterURL: URL?
        public var thumbnailURL: URL?
        public var webURL: URL?
        public var airingSlot: AiringSlot?
        public var nextEpisode: Episode?
        public var previousEpisode: Episode?
        /// Mirrors `nextEpisode?.airstamp` so it can be sorted on in a fetch.
        public private(set) var nextAirstamp: Date?
        /// When the catalog last confirmed this show's details, or `nil` if it never has.
        public var lastRefreshedAt: Date?

        /// Episodes of the current and upcoming seasons, in release order.
        public var episodes: [Episode] = []
        /// Whether to alert the user about new episodes while they're watching the show.
        public var notificationsEnabled: Bool = true

        public init(details: ShowDetails, status: WatchStatus, addedAt: Date) {
            showID = details.id
            name = details.name
            watchStatusRawValue = status.rawValue
            statusChangedAt = addedAt
            self.addedAt = addedAt
            runStatusRawValue = details.runStatus.rawValue
            genres = details.genres
            apply(details)
        }

        public var watchStatus: WatchStatus {
            WatchStatus(rawValue: watchStatusRawValue) ?? .watching
        }

        public func setWatchStatus(_ status: WatchStatus, at date: Date) {
            guard status != watchStatus else { return }
            watchStatusRawValue = status.rawValue
            statusChangedAt = date
        }

        public var runStatus: RunStatus {
            RunStatus(rawValue: runStatusRawValue) ?? .unknown
        }

        /// The platform the catalog reports, ignoring any custom platform.
        public var catalogPlatform: Platform? {
            guard let platformName else { return nil }
            let kind = platformKindRawValue.flatMap(Platform.Kind.init(rawValue:)) ?? .network
            return Platform(name: platformName, kind: kind)
        }

        /// The name of the platform to show to the user.
        public var displayPlatformName: String? {
            let custom = customPlatformName?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let custom, !custom.isEmpty { return custom }
            return platformName
        }

        /// Every episode known for the show, including the next and previous ones, in release order.
        public var knownEpisodes: [Episode] {
            var seen = Set<Int>()
            return (episodes + [previousEpisode, nextEpisode].compactMap(\.self))
                .filter { seen.insert($0.id).inserted }
                .sorted { ($0.airstamp, $0.id) < ($1.airstamp, $1.id) }
        }

        /// Updates catalog-provided fields while keeping the user's own data intact.
        public func apply(_ details: ShowDetails) {
            precondition(details.id == showID, "Applying details for a different show")
            name = details.name
            platformName = details.platform?.name
            platformKindRawValue = details.platform?.kind.rawValue
            runStatusRawValue = details.runStatus.rawValue
            premieredYear = details.premieredYear
            genres = details.genres
            summary = details.summary
            posterURL = details.posterURL
            thumbnailURL = details.thumbnailURL
            webURL = details.webURL
            airingSlot = details.airingSlot
            nextEpisode = details.nextEpisode
            previousEpisode = details.previousEpisode
            nextAirstamp = details.nextEpisode?.airstamp
            episodes = details.episodes
        }

        /// A predicate matching shows with the given status, for use in `@Query`.
        public static func predicate(for status: WatchStatus) -> Predicate<TrackedShow> {
            let rawValue = status.rawValue
            return #Predicate { $0.watchStatusRawValue == rawValue }
        }
    }
}

public typealias TrackedShow = SchemaV2.TrackedShow
