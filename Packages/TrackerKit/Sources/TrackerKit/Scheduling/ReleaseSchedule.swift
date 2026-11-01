import Foundation

/// When a show's next episode becomes available, relative to today.
public enum ReleaseWindow: Hashable, Sendable, Comparable {
    case today
    case tomorrow
    /// Within the next week; the associated value is the start of that day.
    case thisWeek(Date)
    case later
    /// No future episode is known.
    case unscheduled
}

/// A group of items released in the same window, in release order.
public struct ReleaseSection<Item>: Identifiable {
    public var window: ReleaseWindow
    public var items: [Item]

    public var id: ReleaseWindow { window }
}

extension ReleaseSection: Equatable where Item: Equatable {}

/// Groups shows by when their next episode is released, which answers "what's on this week?".
public struct ReleaseSchedule: Sendable {
    public var calendar: Calendar
    public var now: Date

    public init(calendar: Calendar = .autoupdatingCurrent, now: Date = .now) {
        self.calendar = calendar
        self.now = now
    }

    public func window(for episode: Episode?) -> ReleaseWindow {
        guard let episode else { return .unscheduled }
        let today = calendar.startOfDay(for: now)
        let releaseDay = episode.releaseDay(in: calendar)
        guard let days = calendar.dateComponents([.day], from: today, to: releaseDay).day, days >= 0 else {
            // The episode already aired and the catalog hasn't been refreshed since.
            return .unscheduled
        }
        switch days {
        case 0: return .today
        case 1: return .tomorrow
        case 2...6: return .thisWeek(releaseDay)
        default: return .later
        }
    }

    /// Returns sections ordered from soonest to unscheduled. Within a section, items are ordered
    /// by release time, then by name.
    public func sections<Item>(
        for items: [Item],
        nextEpisode: (Item) -> Episode?,
        name: (Item) -> String
    ) -> [ReleaseSection<Item>] {
        let keyed = items.map { item in
            (item: item, episode: nextEpisode(item), window: window(for: nextEpisode(item)))
        }
        let grouped = Dictionary(grouping: keyed, by: \.window)
        return grouped.keys.sorted().map { window in
            let entries = grouped[window, default: []].sorted { lhs, rhs in
                if window != .unscheduled, let left = lhs.episode?.airstamp, let right = rhs.episode?.airstamp,
                    left != right
                {
                    return left < right
                }
                return name(lhs.item).localizedStandardCompare(name(rhs.item)) == .orderedAscending
            }
            return ReleaseSection(window: window, items: entries.map(\.item))
        }
    }
}
