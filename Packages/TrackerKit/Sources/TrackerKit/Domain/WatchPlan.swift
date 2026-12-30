import Foundation

/// When the user intends to watch an episode, as opposed to when it's released.
///
/// Stored in SwiftData and synced through CloudKit. Never change its fields: add a new type instead.
public struct WatchPlan: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var episodeID: Int
    /// The episode's season, number and title when planned, so the plan still reads well if the
    /// episode list isn't loaded.
    public var season: Int?
    public var number: Int?
    public var episodeName: String
    /// The moment the user plans to start watching.
    public var date: Date

    public init(
        id: UUID = UUID(),
        episodeID: Int,
        season: Int?,
        number: Int?,
        episodeName: String,
        date: Date
    ) {
        self.id = id
        self.episodeID = episodeID
        self.season = season
        self.number = number
        self.episodeName = episodeName
        self.date = date
    }

    public init(episode: Episode, date: Date, id: UUID = UUID()) {
        self.init(
            id: id,
            episodeID: episode.id,
            season: episode.season,
            number: episode.number,
            episodeName: episode.name,
            date: date
        )
    }

    /// The time to offer for watching `episode`: 8 PM on `day`, but never before the episode is out.
    ///
    /// An episode that comes out after `day` moves the suggestion to its release day, and one that
    /// airs later than 8 PM moves it to the air time.
    public static func suggestedDate(for episode: Episode?, on day: Date, calendar: Calendar) -> Date {
        let day = max(calendar.startOfDay(for: day), episode?.releaseDay(in: calendar) ?? .distantPast)
        let evening = calendar.date(bySettingHour: 20, minute: 0, second: 0, of: day) ?? day
        guard let episode, episode.hasAirtime else { return evening }
        return max(evening, episode.airstamp)
    }

    /// Short episode code such as `S2 E5`.
    public var code: String? {
        Episode(
            id: episodeID,
            name: episodeName,
            season: season,
            number: number,
            airstamp: date,
            airdate: "",
            hasAirtime: true,
            runtimeMinutes: nil
        ).code
    }
}
