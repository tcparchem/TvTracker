import Foundation

/// Something on a calendar day: an episode's release, or the user's plan to watch an episode.
public struct CalendarEntry<Item>: Identifiable {
    public enum Kind: String, CaseIterable, Hashable, Sendable {
        case release
        case plan
    }

    public var item: Item
    public var kind: Kind
    /// The released episode, or the planned episode when it's in the episode list.
    public var episode: Episode?
    /// The plan, for `.plan` entries.
    public var plan: WatchPlan?
    /// The start of the entry's day, in the calendar's time zone.
    public var day: Date
    /// When the entry happens: the plan's time, or the release time (the day's start for
    /// date-only releases).
    public var time: Date
    /// `false` for date-only releases.
    public var hasTime: Bool

    public var id: String {
        switch kind {
        case .release: "release-\(episode?.id ?? 0)"
        case .plan: "plan-\(plan?.id.uuidString ?? "")"
        }
    }

    public var episodeID: Int? { plan?.episodeID ?? episode?.id }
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

    /// Releases and plans within `interval`, keyed by day and in time order within each day:
    /// date-only releases first, then by time, with a release before a plan at the same time.
    ///
    /// - Parameter kinds: Which entries to include, such as only plans.
    public func entries<Item>(
        of items: [Item],
        episodes: (Item) -> [Episode],
        plans: (Item) -> [WatchPlan],
        name: (Item) -> String,
        in interval: DateInterval,
        kinds: Set<CalendarEntry<Item>.Kind> = Set(CalendarEntry<Item>.Kind.allCases)
    ) -> [Date: [CalendarEntry<Item>]] {
        var byDay: [Date: [CalendarEntry<Item>]] = [:]
        func add(_ entry: CalendarEntry<Item>) {
            guard interval.start <= entry.day, entry.day < interval.end else { return }
            byDay[entry.day, default: []].append(entry)
        }
        for item in items {
            let itemEpisodes = episodes(item)
            if kinds.contains(.release) {
                for episode in itemEpisodes {
                    let day = episode.releaseDay(in: calendar)
                    add(
                        CalendarEntry(
                            item: item,
                            kind: .release,
                            episode: episode,
                            plan: nil,
                            day: day,
                            time: episode.hasAirtime ? episode.airstamp : day,
                            hasTime: episode.hasAirtime
                        )
                    )
                }
            }
            if kinds.contains(.plan) {
                let byID = Dictionary(itemEpisodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                for plan in plans(item) {
                    add(
                        CalendarEntry(
                            item: item,
                            kind: .plan,
                            episode: byID[plan.episodeID],
                            plan: plan,
                            day: calendar.startOfDay(for: plan.date),
                            time: plan.date,
                            hasTime: true
                        )
                    )
                }
            }
        }
        return byDay.mapValues { entries in
            entries.sorted { lhs, rhs in
                if lhs.hasTime != rhs.hasTime { return !lhs.hasTime }
                if lhs.time != rhs.time { return lhs.time < rhs.time }
                if lhs.kind != rhs.kind { return lhs.kind == .release }
                return name(lhs.item).localizedStandardCompare(name(rhs.item)) == .orderedAscending
            }
        }
    }
}
