import Foundation

/// Groups finished shows by the year the user marked them watched.
public enum WatchHistory {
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
