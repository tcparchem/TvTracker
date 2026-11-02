import Foundation

/// What the widgets show, written by the app to the shared App Group folder.
///
/// The widgets never open the synced database; they only read this file. That keeps the CloudKit
/// store owned by one process.
public struct WidgetSnapshot: Codable, Equatable, Sendable {
    public struct Item: Codable, Equatable, Sendable, Identifiable {
        public enum Kind: String, Codable, Sendable {
            case release
            case plan
        }

        public var id: String
        public var kind: Kind
        public var showID: Int
        public var showName: String
        public var platform: String?
        public var episodeID: Int
        /// The episode code only, never the title, so widgets can't spoil anything.
        public var code: String?
        public var time: Date
        public var hasTime: Bool
        /// Whether the episode has been released, so it can be marked watched.
        public var isReleased: Bool

        public init(
            id: String,
            kind: Kind,
            showID: Int,
            showName: String,
            platform: String?,
            episodeID: Int,
            code: String?,
            time: Date,
            hasTime: Bool,
            isReleased: Bool
        ) {
            self.id = id
            self.kind = kind
            self.showID = showID
            self.showName = showName
            self.platform = platform
            self.episodeID = episodeID
            self.code = code
            self.time = time
            self.hasTime = hasTime
            self.isReleased = isReleased
        }
    }

    public static let maximumItems = 12
    public static let daysAhead = 7

    public var generatedAt: Date
    /// Unwatched releases and plans from the start of today, in time order.
    public var items: [Item]

    public init(generatedAt: Date, items: [Item]) {
        self.generatedAt = generatedAt
        self.items = items
    }

    /// Builds the snapshot from today through the next week: releases of shows being watched and the
    /// user's plans, leaving out watched episodes.
    public static func make<Show>(
        shows: [Show],
        showID: (Show) -> Int,
        name: (Show) -> String,
        platform: (Show) -> String?,
        releases: (Show) -> [Episode],
        plans: (Show) -> [WatchPlan],
        watchedIDs: (Show) -> Set<Int>,
        calendar: Calendar,
        now: Date
    ) -> WidgetSnapshot {
        let start = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: daysAhead + 1, to: start) ?? start
        let entries = EpisodeCalendar(calendar: calendar).entries(
            of: shows,
            episodes: releases,
            plans: plans,
            name: name,
            in: DateInterval(start: start, end: end)
        )
        let items = entries.keys.sorted().flatMap { entries[$0] ?? [] }
            .compactMap { entry -> Item? in
                guard let episodeID = entry.episodeID, !watchedIDs(entry.item).contains(episodeID) else { return nil }
                let releaseDate = entry.episode?.airstamp
                return Item(
                    id: entry.id,
                    kind: entry.kind == .plan ? .plan : .release,
                    showID: showID(entry.item),
                    showName: name(entry.item),
                    platform: platform(entry.item),
                    episodeID: episodeID,
                    code: entry.plan?.code ?? entry.episode?.code,
                    time: entry.time,
                    hasTime: entry.hasTime,
                    isReleased: releaseDate.map { $0 <= now } ?? (entry.kind == .plan)
                )
            }
        return WidgetSnapshot(generatedAt: now, items: Array(items.prefix(maximumItems)))
    }

    /// The items to show at `date`: everything from that day on.
    public func items(at date: Date, calendar: Calendar) -> [Item] {
        let day = calendar.startOfDay(for: date)
        return items.filter { $0.time >= day || calendar.isDate($0.time, inSameDayAs: date) }
    }

    /// When the widget should show something different: the next midnight.
    public func nextRefresh(after date: Date, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)) ?? date.addingTimeInterval(86_400)
    }

    /// Removes an episode the user marked watched in the widget.
    public mutating func removeEpisode(_ episodeID: Int, of showID: Int) {
        items.removeAll { $0.showID == showID && $0.episodeID == episodeID }
    }
}

extension WidgetSnapshot.Item {
    /// "9:00 PM" today, "Tomorrow, 9:00 PM", or "Thu, 9:00 PM" later in the week.
    public func timeLabel(now: Date, calendar: Calendar, locale: Locale = .autoupdatingCurrent) -> String {
        var timeStyle = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar)
        timeStyle.timeZone = calendar.timeZone
        var dayStyle = Date.FormatStyle(locale: locale, calendar: calendar).weekday(.abbreviated)
        dayStyle.timeZone = calendar.timeZone
        let time = hasTime ? time.formatted(timeStyle) : nil
        if calendar.isDate(self.time, inSameDayAs: now) {
            return time ?? String(localized: "Today", bundle: .module, locale: locale)
        }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now).map {
            calendar.isDate(self.time, inSameDayAs: $0)
        }
        let day =
            tomorrow == true
            ? String(localized: "Tomorrow", bundle: .module, locale: locale) : self.time.formatted(dayStyle)
        return [day, time].compactMap(\.self).joined(separator: ", ")
    }
}
