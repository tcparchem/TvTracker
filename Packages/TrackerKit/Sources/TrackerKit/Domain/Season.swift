import Foundation

/// A season of a show, as listed by the catalog.
///
/// Stored in SwiftData. Changing its fields changes the store's schema, so add a new schema
/// version with a migration first.
public struct SeasonSummary: Codable, Hashable, Sendable, Identifiable {
    /// The catalog's identifier, used to load the season's episodes.
    public var id: Int
    public var number: Int?
    public var name: String?
    /// How many episodes are planned, when announced.
    public var episodeCount: Int?
    /// The premiere date in the broadcaster's time zone, formatted `yyyy-MM-dd`.
    public var premiereDate: String?
    public var endDate: String?

    public init(
        id: Int,
        number: Int?,
        name: String? = nil,
        episodeCount: Int? = nil,
        premiereDate: String? = nil,
        endDate: String? = nil
    ) {
        self.id = id
        self.number = number
        self.name = name
        self.episodeCount = episodeCount
        self.premiereDate = premiereDate
        self.endDate = endDate
    }
}

/// An episode as shown in the episode guide. Unlike `Episode` it's never stored, so it can carry
/// display-only details such as the summary.
public struct GuideEpisode: Hashable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var season: Int?
    /// `nil` for specials.
    public var number: Int?
    /// The release moment, when announced.
    public var airstamp: Date?
    /// The release date in the broadcaster's time zone, formatted `yyyy-MM-dd`; empty when unknown.
    public var airdate: String
    public var hasAirtime: Bool
    public var runtimeMinutes: Int?
    public var summary: String?
    public var imageURL: URL?

    public init(
        id: Int,
        name: String,
        season: Int?,
        number: Int?,
        airstamp: Date?,
        airdate: String,
        hasAirtime: Bool,
        runtimeMinutes: Int?,
        summary: String?,
        imageURL: URL?
    ) {
        self.id = id
        self.name = name
        self.season = season
        self.number = number
        self.airstamp = airstamp
        self.airdate = airdate
        self.hasAirtime = hasAirtime
        self.runtimeMinutes = runtimeMinutes
        self.summary = summary
        self.imageURL = imageURL
    }

    /// The same episode in the scheduling model, when its release date is known.
    public var scheduled: Episode? {
        guard let airstamp else { return nil }
        return Episode(
            id: id,
            name: name,
            season: season,
            number: number,
            airstamp: airstamp,
            airdate: airdate,
            hasAirtime: hasAirtime,
            runtimeMinutes: runtimeMinutes
        )
    }
}
