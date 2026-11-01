import Foundation

/// Where a show is broadcast or streamed.
public struct Platform: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable {
        /// A traditional broadcast or cable network, such as HBO or NBC.
        case network
        /// A streaming service, such as Netflix or Apple TV.
        case streaming
    }

    public var name: String
    public var kind: Kind

    public init(name: String, kind: Kind) {
        self.name = name
        self.kind = kind
    }
}

/// The production status of a show as reported by the catalog.
public enum RunStatus: String, Codable, Sendable, CaseIterable {
    case running
    case ended
    case toBeDetermined
    case inDevelopment
    case unknown

    init(catalogValue: String?) {
        switch catalogValue?.lowercased() {
        case "running": self = .running
        case "ended": self = .ended
        case "to be determined": self = .toBeDetermined
        case "in development": self = .inDevelopment
        default: self = .unknown
        }
    }
}

/// The weekly slot a show airs in, expressed in the broadcaster's time zone.
///
/// Stored in SwiftData by every schema version. Never change its fields: add a new type instead.
public struct AiringSlot: Codable, Hashable, Sendable {
    /// Weekdays using `Calendar` numbering (1 = Sunday ... 7 = Saturday).
    public var weekdays: [Int]
    /// Local air time as `HH:mm`, or `nil` when the catalog has no fixed time.
    public var time: String?
    /// IANA identifier of the broadcaster's time zone, when known.
    public var timeZoneIdentifier: String?

    public init(weekdays: [Int], time: String?, timeZoneIdentifier: String?) {
        self.weekdays = weekdays
        self.time = time
        self.timeZoneIdentifier = timeZoneIdentifier
    }
}

/// Everything the catalog knows about a show.
public struct ShowDetails: Hashable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var platform: Platform?
    public var runStatus: RunStatus
    public var premieredYear: Int?
    public var genres: [String]
    public var summary: String?
    /// Full-size poster artwork.
    public var posterURL: URL?
    /// Small poster artwork suitable for list rows.
    public var thumbnailURL: URL?
    public var webURL: URL?
    public var airingSlot: AiringSlot?
    public var nextEpisode: Episode?
    public var previousEpisode: Episode?
    /// Every episode, in release order; for very long shows, only the current and upcoming seasons.
    /// Empty for search results.
    public var episodes: [Episode]
    /// Every season, in order. Empty for search results.
    public var seasons: [SeasonSummary]
    /// The show's IMDb identifier, such as `tt4574334`.
    public var imdbID: String?

    public init(
        id: Int,
        name: String,
        platform: Platform?,
        runStatus: RunStatus,
        premieredYear: Int?,
        genres: [String],
        summary: String?,
        posterURL: URL?,
        thumbnailURL: URL?,
        webURL: URL?,
        airingSlot: AiringSlot?,
        nextEpisode: Episode?,
        previousEpisode: Episode?,
        episodes: [Episode] = [],
        seasons: [SeasonSummary] = [],
        imdbID: String? = nil
    ) {
        self.id = id
        self.name = name
        self.platform = platform
        self.runStatus = runStatus
        self.premieredYear = premieredYear
        self.genres = genres
        self.summary = summary
        self.posterURL = posterURL
        self.thumbnailURL = thumbnailURL
        self.webURL = webURL
        self.airingSlot = airingSlot
        self.nextEpisode = nextEpisode
        self.previousEpisode = previousEpisode
        self.episodes = episodes
        self.seasons = seasons
        self.imdbID = imdbID
    }

    /// The show's IMDb page, when its identifier looks valid.
    public var imdbURL: URL? { IMDb.url(forTitle: imdbID) }
}
