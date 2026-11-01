import Foundation

/// A single episode of a show, as needed for scheduling.
///
/// Stored in SwiftData by every schema version. Never change its fields: add a new type instead.
public struct Episode: Codable, Hashable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var season: Int?
    public var number: Int?
    /// The exact moment the episode airs or is released.
    public var airstamp: Date
    /// The calendar date of release in the broadcaster's own time zone, formatted `yyyy-MM-dd`.
    public var airdate: String
    /// `false` when the source only knows the release date (common for streaming drops).
    public var hasAirtime: Bool
    public var runtimeMinutes: Int?

    public init(
        id: Int,
        name: String,
        season: Int?,
        number: Int?,
        airstamp: Date,
        airdate: String,
        hasAirtime: Bool,
        runtimeMinutes: Int?
    ) {
        self.id = id
        self.name = name
        self.season = season
        self.number = number
        self.airstamp = airstamp
        self.airdate = airdate
        self.hasAirtime = hasAirtime
        self.runtimeMinutes = runtimeMinutes
    }

    /// Short episode code such as `S2 E5`, or `nil` when the numbering is unknown.
    public var code: String? {
        switch (season, number) {
        case (let season?, let number?): "S\(season) E\(number)"
        case (let season?, nil): "S\(season)"
        case (nil, let number?): "E\(number)"
        case (nil, nil): nil
        }
    }

    /// The start of the day the episode becomes available, in `calendar`'s time zone.
    ///
    /// Episodes with a known air time use the exact moment converted to local time. Date-only
    /// releases keep their published calendar date, so a Friday streaming drop is shown on
    /// Friday regardless of the viewer's time zone.
    public func releaseDay(in calendar: Calendar) -> Date {
        if !hasAirtime, let components = Self.dateComponents(fromAirdate: airdate),
            let day = calendar.date(from: components)
        {
            return calendar.startOfDay(for: day)
        }
        return calendar.startOfDay(for: airstamp)
    }

    static func dateComponents(fromAirdate airdate: String) -> DateComponents? {
        let parts = airdate.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return DateComponents(year: parts[0], month: parts[1], day: parts[2])
    }
}
