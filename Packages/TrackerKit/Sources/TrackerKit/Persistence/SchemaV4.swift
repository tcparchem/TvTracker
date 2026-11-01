import Foundation
import SwiftData

/// The fourth shipped version of the on-device store, kept so existing stores can be migrated.
/// It added watched episodes.
///
/// Frozen: never change these stored properties. Behaviour lives on the current schema's model.
public enum SchemaV4: VersionedSchema {
    public static var versionIdentifier: Schema.Version { Schema.Version(4, 0, 0) }

    public static var models: [any PersistentModel.Type] { [TrackedShow.self] }

    @Model
    public final class TrackedShow {
        @Attribute(.unique) var showID: Int
        var name: String
        var watchStatusRawValue: String
        var statusChangedAt: Date
        var addedAt: Date
        var platformName: String?
        var platformKindRawValue: String?
        var customPlatformName: String?
        var runStatusRawValue: String
        var premieredYear: Int?
        var genres: [String]
        var summary: String?
        var posterURL: URL?
        var thumbnailURL: URL?
        var webURL: URL?
        var airingSlot: AiringSlot?
        var nextEpisode: Episode?
        var previousEpisode: Episode?
        var nextAirstamp: Date?
        var lastRefreshedAt: Date?
        var episodes: [Episode] = []
        var notificationsEnabled: Bool = true
        var seasons: [SeasonSummary] = []
        var imdbID: String?
        var recommendedBy: String?
        var watchedEpisodeIDs: [Int] = []
        var marksAiredEpisodesWatchedOnRefresh: Bool = false

        init(showID: Int, name: String, watchStatusRawValue: String, addedAt: Date) {
            self.showID = showID
            self.name = name
            self.watchStatusRawValue = watchStatusRawValue
            statusChangedAt = addedAt
            self.addedAt = addedAt
            runStatusRawValue = RunStatus.running.rawValue
            genres = []
        }
    }
}
