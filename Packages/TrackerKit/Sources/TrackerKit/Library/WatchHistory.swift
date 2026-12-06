import Foundation

/// How the watched list is ordered.
public enum WatchedOrder: String, CaseIterable, Sendable, Identifiable {
    /// Newest finish first.
    case recentlyFinished
    case name

    public var id: Self { self }
}

/// Orders finished shows, and groups them by the year the user marked them watched.
public enum WatchHistory {
    public static func sorted<Show>(
        _ shows: [Show],
        by order: WatchedOrder,
        finishedAt: (Show) -> Date,
        name: (Show) -> String
    ) -> [Show] {
        shows.sorted { lhs, rhs in
            switch order {
            case .recentlyFinished where finishedAt(lhs) != finishedAt(rhs): finishedAt(lhs) > finishedAt(rhs)
            case .recentlyFinished, .name: name(lhs).localizedStandardCompare(name(rhs)) == .orderedAscending
            }
        }
    }

    /// The distinct years of `dates`, newest first.
    public static func years(of dates: [Date], calendar: Calendar = .autoupdatingCurrent) -> [Int] {
        Set(dates.map { calendar.component(.year, from: $0) }).sorted(by: >)
    }

    /// `true` when `date` falls in `year`, or when `year` is `nil` (no filter).
    public static func date(_ date: Date, isIn year: Int?, calendar: Calendar = .autoupdatingCurrent) -> Bool {
        guard let year else { return true }
        return calendar.component(.year, from: date) == year
    }
}
