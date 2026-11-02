import Foundation
import SwiftData

/// The current store, which syncs through the user's private iCloud database. Adds watch plans.
///
/// CloudKit sync allows no unique constraints and needs a default value for every stored property.
/// Duplicates that two devices create are merged by `ShowLibrary.mergeDuplicates()`.
///
/// To change stored properties, freeze this schema like `SchemaV5`, add a `SchemaV7`, and add a
/// migration stage to `TrackerMigrationPlan`. Only add properties: CloudKit can't remove or rename
/// fields once they reach production.
public enum SchemaV6: VersionedSchema {
    public static var versionIdentifier: Schema.Version { Schema.Version(6, 0, 0) }

    public static var models: [any PersistentModel.Type] { [TrackedShow.self] }

    @Model
    public final class TrackedShow {
        /// The TVmaze identifier of the show. Not unique in the store while devices sync.
        public private(set) var showID: Int = 0
        public var name: String = ""
        private var watchStatusRawValue: String = WatchStatus.watching.rawValue
        public internal(set) var statusChangedAt: Date = Date.distantPast
        public internal(set) var addedAt: Date = Date.distantPast
        /// A random identifier that orders duplicates the same way on every device.
        public internal(set) var syncKey: String = ""

        public var platformName: String?
        private var platformKindRawValue: String?
        /// A platform chosen by the user, which takes precedence over the catalog's.
        public var customPlatformName: String?

        private var runStatusRawValue: String = RunStatus.unknown.rawValue
        public var premieredYear: Int?
        public var genres: [String] = []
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
        /// Whether to send this show's episode, new season and renewal alerts.
        public var notificationsEnabled: Bool = true

        /// Every season, in order.
        public var seasons: [SeasonSummary] = []
        /// The show's IMDb identifier, such as `tt4574334`.
        public var imdbID: String?
        /// Who suggested the show, such as a friend's name.
        public var recommendedBy: String?

        /// The identifiers of the episodes the user has watched.
        public var watchedEpisodeIDs: [Int] = []
        /// When `true`, the next refresh marks every aired episode watched. Set for shows marked
        /// watched before their episodes were known, such as while offline.
        public var marksAiredEpisodesWatchedOnRefresh: Bool = false

        /// When the user plans to watch episodes, at most one plan per episode.
        public var watchPlans: [WatchPlan] = []

        public init(details: ShowDetails, status: WatchStatus, addedAt: Date) {
            showID = details.id
            name = details.name
            watchStatusRawValue = status.rawValue
            statusChangedAt = addedAt
            self.addedAt = addedAt
            syncKey = UUID().uuidString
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

        public var imdbURL: URL? { IMDb.url(forTitle: imdbID) }

        /// The plan to watch an episode, if there is one.
        public func watchPlan(forEpisode episodeID: Int) -> WatchPlan? {
            watchPlans.first { $0.episodeID == episodeID }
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
            seasons = details.seasons
            imdbID = details.imdbID
        }

        /// A predicate matching shows with the given status, for use in `@Query`.
        public static func predicate(for status: WatchStatus) -> Predicate<TrackedShow> {
            let rawValue = status.rawValue
            return #Predicate { $0.watchStatusRawValue == rawValue }
        }
    }
}

public typealias TrackedShow = SchemaV6.TrackedShow
