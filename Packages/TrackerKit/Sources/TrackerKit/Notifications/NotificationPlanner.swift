import Foundation

/// A local notification ready to hand to the system.
public struct PlannedNotification: Equatable, Sendable, Identifiable {
    public static let identifierPrefix = "episode-"

    public var id: String
    public var showID: Int
    public var title: String
    public var subtitle: String
    public var body: String
    public var fireDate: Date
    /// The wall-clock moment to fire at, so the alert follows the device into new time zones.
    public var fireComponents: DateComponents
}

/// What the planner needs to know about a show.
public struct NotificationSource: Sendable {
    public var showID: Int
    public var showName: String
    public var platformName: String?
    public var episodes: [Episode]

    public init(showID: Int, showName: String, platformName: String?, episodes: [Episode]) {
        self.showID = showID
        self.showName = showName
        self.platformName = platformName
        self.episodes = episodes
    }
}

/// Decides which episode alerts to schedule. Pure, so it's easy to test.
public struct NotificationPlanner: Sendable {
    /// iOS keeps at most 64 pending local notifications per app; leave a little headroom.
    public static let maximumPending = 60

    public var calendar: Calendar
    public var locale: Locale

    public init(calendar: Calendar = .autoupdatingCurrent, locale: Locale = .autoupdatingCurrent) {
        self.calendar = calendar
        self.locale = locale
    }

    /// The soonest future alerts across all `sources`, at most `maximumPending`.
    public func plan(
        for sources: [NotificationSource],
        preferences: NotificationPreferences,
        now: Date
    ) -> [PlannedNotification] {
        guard preferences.isEnabled else { return [] }
        var planned: [PlannedNotification] = []
        for source in sources {
            for episode in source.episodes {
                guard let fireDate = fireDate(for: episode, preferences: preferences), fireDate > now else {
                    continue
                }
                planned.append(notification(for: episode, of: source, firingAt: fireDate))
            }
        }
        return Array(planned.sorted { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }.prefix(Self.maximumPending))
    }

    func fireDate(for episode: Episode, preferences: NotificationPreferences) -> Date? {
        let reminder = calendar.date(
            bySettingHour: preferences.reminderHour,
            minute: preferences.reminderMinute,
            second: 0,
            of: episode.releaseDay(in: calendar)
        )
        switch preferences.timing {
        case .releaseDay: return reminder
        case .atRelease: return episode.hasAirtime ? episode.airstamp : reminder
        }
    }

    private func notification(
        for episode: Episode,
        of source: NotificationSource,
        firingAt fireDate: Date
    ) -> PlannedNotification {
        PlannedNotification(
            id: PlannedNotification.identifierPrefix + String(episode.id),
            showID: source.showID,
            title: source.showName,
            subtitle: [episode.code, episode.name.isEmpty ? nil : episode.name].compactMap(\.self)
                .joined(separator: " · "),
            body: body(for: episode, platform: source.platformName, firingAt: fireDate),
            fireDate: fireDate,
            fireComponents: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        )
    }

    private func body(for episode: Episode, platform: String?, firingAt fireDate: Date) -> String {
        guard episode.hasAirtime else {
            return if let platform {
                String(localized: "New episode out today on \(platform).", bundle: .module, locale: locale)
            } else {
                String(localized: "New episode out today.", bundle: .module, locale: locale)
            }
        }
        var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar)
        style.timeZone = calendar.timeZone
        let time = episode.airstamp.formatted(style)
        if episode.airstamp > fireDate {
            return if let platform {
                String(localized: "New episode today at \(time) on \(platform).", bundle: .module, locale: locale)
            } else {
                String(localized: "New episode today at \(time).", bundle: .module, locale: locale)
            }
        }
        return if let platform {
            String(
                localized: "New episode out now on \(platform). It came out at \(time).", bundle: .module,
                locale: locale)
        } else {
            String(localized: "New episode out now. It came out at \(time).", bundle: .module, locale: locale)
        }
    }
}
