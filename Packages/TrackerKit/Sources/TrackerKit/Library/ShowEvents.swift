import Foundation

/// Something newsworthy that happened to a tracked show between two refreshes.
public struct ShowEvent: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// A season numbered higher than any seen before was announced, possibly with a premiere date
        /// (`yyyy-MM-dd`).
        case newSeason(number: Int, premiereDate: String?)
        /// The latest season, previously undated, now has a premiere date (`yyyy-MM-dd`).
        case premiereScheduled(season: Int, premiereDate: String)
        /// The show went from awaiting renewal, or ended, back to running.
        case renewed
    }

    public var showID: Int
    public var showName: String
    public var kind: Kind

    public init(showID: Int, showName: String, kind: Kind) {
        self.showID = showID
        self.showName = showName
        self.kind = kind
    }
}

/// What a show looked like before a refresh, for spotting news.
public struct SeasonSnapshot: Sendable {
    public var runStatus: RunStatus
    public var seasons: [SeasonSummary]

    public init(runStatus: RunStatus, seasons: [SeasonSummary]) {
        self.runStatus = runStatus
        self.seasons = seasons
    }
}

/// Compares a show before and after a refresh to find renewals and new seasons. Pure, so it's easy
/// to test.
public enum SeasonChangeDetector {
    /// At most one event: the most specific news wins.
    ///
    /// - Parameters:
    ///   - today: Today's date as `yyyy-MM-dd`, so past premiere dates aren't announced as news.
    /// - Returns: No events when there's nothing to compare against, such as the first refresh.
    public static func events(from old: SeasonSnapshot, to new: ShowDetails, today: String) -> [ShowEvent.Kind] {
        guard let oldLatest = latestSeason(in: old.seasons), let newLatest = latestSeason(in: new.seasons),
            let oldNumber = oldLatest.number, let newNumber = newLatest.number
        else { return [] }

        if newNumber > oldNumber {
            let premiere = newLatest.premiereDate.flatMap { $0 >= today ? $0 : nil }
            return [.newSeason(number: newNumber, premiereDate: premiere)]
        }
        if newNumber == oldNumber, oldLatest.premiereDate == nil, let premiere = newLatest.premiereDate,
            premiere >= today
        {
            return [.premiereScheduled(season: newNumber, premiereDate: premiere)]
        }
        if [.toBeDetermined, .ended].contains(old.runStatus), new.runStatus == .running {
            return [.renewed]
        }
        return []
    }

    private static func latestSeason(in seasons: [SeasonSummary]) -> SeasonSummary? {
        seasons.filter { $0.number != nil }.max { ($0.number ?? 0) < ($1.number ?? 0) }
    }
}
