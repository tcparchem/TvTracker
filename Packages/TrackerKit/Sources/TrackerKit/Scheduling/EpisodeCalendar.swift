import Foundation

/// One episode on a calendar day, together with the item (usually a show) it belongs to.
public struct EpisodeOccurrence<Item>: Identifiable {
    public var item: Item
    public var episode: Episode
    /// The start of the day the episode is released, in the calendar's time zone.
    public var day: Date

    public var id: Int { episode.id }
}

/// Date math for the month, week and day calendar views.
public struct EpisodeCalendar: Sendable {
    public enum Scope: String, CaseIterable, Identifiable, Sendable {
        case month
        case week
        case day

        public var id: Self { self }

        var component: Calendar.Component {
            switch self {
            case .month: .month
            case .week: .weekOfYear
            case .day: .day
            }
        }
    }

    public var calendar: Calendar

    public init(calendar: Calendar = .autoupdatingCurrent) {
        self.calendar = calendar
    }

    /// The month, week (starting on the locale's first weekday) or day containing `date`.
    public func interval(containing date: Date, scope: Scope) -> DateInterval {
        calendar.dateInterval(of: scope.component, for: date)
            ?? DateInterval(start: calendar.startOfDay(for: date), duration: 86_400)
    }

    /// Moves `date` by whole periods, such as one month forward or one week back.
    public func date(byAdding periods: Int, of scope: Scope, to date: Date) -> Date {
        calendar.date(byAdding: scope.component, value: periods, to: date) ?? date
    }

    /// The start of every day in `interval`.
    public func days(in interval: DateInterval) -> [Date] {
        var days: [Date] = []
        var day = calendar.startOfDay(for: interval.start)
        while day < interval.end {
            days.append(day)
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return days
    }

    /// The cells of a month grid, row by row: `nil` pads the first and last weeks so each row
    /// starts on the locale's first weekday.
    public func monthGrid(containing date: Date) -> [Date?] {
        let days = days(in: interval(containing: date, scope: .month))
        guard let first = days.first else { return [] }
        let leading = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        let cells: [Date?] = Array(repeating: nil, count: leading) + days.map(Optional.some)
        let trailing = (7 - cells.count % 7) % 7
        return cells + Array(repeating: nil, count: trailing)
    }

    /// Weekday symbols ordered from the locale's first weekday.
    public func orderedWeekdaySymbols(_ symbols: [String]) -> [String] {
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }

    /// Episodes released within `interval`, keyed by release day and ordered within each day:
    /// date-only releases first, then by time, then by item name.
    public func occurrences<Item>(
        of items: [Item],
        episodes: (Item) -> [Episode],
        name: (Item) -> String,
        in interval: DateInterval
    ) -> [Date: [EpisodeOccurrence<Item>]] {
        var byDay: [Date: [EpisodeOccurrence<Item>]] = [:]
        for item in items {
            for episode in episodes(item) {
                let day = episode.releaseDay(in: calendar)
                guard interval.start <= day, day < interval.end else { continue }
                byDay[day, default: []].append(EpisodeOccurrence(item: item, episode: episode, day: day))
            }
        }
        return byDay.mapValues { occurrences in
            occurrences.sorted { lhs, rhs in
                if lhs.episode.hasAirtime != rhs.episode.hasAirtime { return !lhs.episode.hasAirtime }
                if lhs.episode.hasAirtime, lhs.episode.airstamp != rhs.episode.airstamp {
                    return lhs.episode.airstamp < rhs.episode.airstamp
                }
                return name(lhs.item).localizedStandardCompare(name(rhs.item)) == .orderedAscending
            }
        }
    }
}
