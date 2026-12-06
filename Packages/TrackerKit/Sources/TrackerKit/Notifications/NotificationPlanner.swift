import Foundation

/// A local notification ready to hand to the system.
public struct PlannedNotification: Equatable, Sendable, Identifiable {
    /// Scheduled episode alerts, which are all replaced whenever the plan is rebuilt.
    public static let identifierPrefix = "episode-"
    /// Scheduled watch plan reminders, which are also replaced whenever the plan is rebuilt.
    public static let planIdentifierPrefix = "plan-"
    /// Scheduled alerts a week before a finished show returns, also replaced on each rebuild.
    public static let premiereIdentifierPrefix = "premiere-"
    /// Every prefix of scheduled alerts. News alerts use other identifiers, so rebuilding keeps them.
    public static let scheduledPrefixes = [identifierPrefix, planIdentifierPrefix, premiereIdentifierPrefix]
    /// Alerts with a Mark Watched action.
    public static let watchPlanCategory = "WATCH_PLAN"
    /// Alerts about a finished show, with a Watch New Season action.
    public static let newSeasonCategory = "NEW_SEASON"

    public var id: String
    public var showID: Int
    public var title: String
    public var subtitle: String
    public var body: String
    public var fireDate: Date
    /// The wall-clock moment to fire at, so the alert follows the device into new time zones.
    /// `nil` delivers the alert right away.
    public var fireComponents: DateComponents?
    /// The episode the alert is about, for actions such as Mark Watched.
    public var episodeID: Int? = nil
    /// The category that gives the alert its actions.
    public var categoryIdentifier: String? = nil
}

/// A show's watch plans, for plan reminders.
public struct PlanReminderSource: Sendable {
    public var showID: Int
    public var showName: String
    public var platformName: String?
    public var plans: [WatchPlan]
    public var watchedEpisodeIDs: Set<Int>
    /// Episodes whose titles would be spoilers, so reminders leave them out.
    public var hiddenEpisodeIDs: Set<Int>

    public init(
        showID: Int,
        showName: String,
        platformName: String?,
        plans: [WatchPlan],
        watchedEpisodeIDs: Set<Int>,
        hiddenEpisodeIDs: Set<Int> = []
    ) {
        self.showID = showID
        self.showName = showName
        self.platformName = platformName
        self.plans = plans
        self.watchedEpisodeIDs = watchedEpisodeIDs
        self.hiddenEpisodeIDs = hiddenEpisodeIDs
    }
}

/// What the planner needs to know about a show.
public struct NotificationSource: Sendable {
    public enum Scope: Sendable {
        /// Every new episode: shows being watched.
        case allEpisodes
        /// Only the first episode of each later season: finished shows that might come back.
        case seasonPremieres
    }

    public var showID: Int
    public var showName: String
    public var platformName: String?
    public var episodes: [Episode]
    public var scope: Scope
    /// Episodes whose titles would be spoilers, so alerts leave them out.
    public var hiddenEpisodeIDs: Set<Int>
    /// The show's seasons, which can be dated before their episodes are listed.
    public var seasons: [SeasonSummary]

    public init(
        showID: Int,
        showName: String,
        platformName: String?,
        episodes: [Episode],
        scope: Scope = .allEpisodes,
        hiddenEpisodeIDs: Set<Int> = [],
        seasons: [SeasonSummary] = []
    ) {
        self.seasons = seasons
        self.showID = showID
        self.showName = showName
        self.platformName = platformName
        self.episodes = episodes
        self.scope = scope
        self.hiddenEpisodeIDs = hiddenEpisodeIDs
    }
}

/// Decides which alerts to send and what they say. Pure, so it's easy to test.
public struct NotificationPlanner: Sendable {
    /// iOS keeps at most 64 pending local notifications per app; leave a little headroom.
    public static let maximumPending = 60

    public var calendar: Calendar
    public var locale: Locale

    public init(calendar: Calendar = .autoupdatingCurrent, locale: Locale = .autoupdatingCurrent) {
        self.calendar = calendar
        self.locale = locale
    }

    /// The soonest future episode alerts across all `sources`, at most `maximumPending`.
    ///
    /// Episode alerts follow `isEnabled`; season premiere alerts for finished shows, a week ahead and
    /// on the day, follow `seasonAlertsEnabled`.
    public func plan(
        for sources: [NotificationSource],
        reminders: [PlanReminderSource] = [],
        preferences: NotificationPreferences,
        now: Date
    ) -> [PlannedNotification] {
        var planned: [PlannedNotification] = []
        if preferences.planRemindersEnabled {
            for source in reminders {
                for plan in source.plans where plan.date > now && !source.watchedEpisodeIDs.contains(plan.episodeID) {
                    planned.append(reminder(for: plan, of: source))
                }
            }
        }
        for source in sources {
            let episodes: [Episode]
            switch source.scope {
            case .allEpisodes:
                guard preferences.isEnabled else { continue }
                episodes = source.episodes
            case .seasonPremieres:
                guard preferences.seasonAlertsEnabled else { continue }
                episodes = source.episodes.filter(Self.isLaterSeasonPremiere)
                planned += weekAheadNotifications(for: source, preferences: preferences, now: now)
            }
            for episode in episodes {
                guard let fireDate = fireDate(for: episode, preferences: preferences), fireDate > now else {
                    continue
                }
                planned.append(notification(for: episode, of: source, firingAt: fireDate))
            }
        }
        return Array(planned.sorted { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }.prefix(Self.maximumPending))
    }

    /// An alert, delivered right away, announcing a renewal or new season.
    public func notification(for event: ShowEvent) -> PlannedNotification {
        let (id, body): (String, String)
        switch event.kind {
        case .newSeason(let number, let premiere?):
            id = "season-\(event.showID)-\(number)-announced"
            body = String(
                localized: "Season \(number) is coming \(formattedDate(premiere)).",
                bundle: .module,
                locale: locale
            )
        case .newSeason(let number, nil):
            id = "season-\(event.showID)-\(number)-announced"
            body = String(localized: "Renewed for season \(number).", bundle: .module, locale: locale)
        case .premiereScheduled(let season, let premiere):
            id = "season-\(event.showID)-\(season)-dated"
            body = String(
                localized: "Season \(season) premieres \(formattedDate(premiere)).",
                bundle: .module,
                locale: locale
            )
        case .renewed:
            id = "season-\(event.showID)-renewed"
            body = String(localized: "Renewed! More episodes are on the way.", bundle: .module, locale: locale)
        }
        return PlannedNotification(
            id: id,
            showID: event.showID,
            title: event.showName,
            subtitle: "",
            body: body,
            fireDate: .now,
            fireComponents: nil
        )
    }

    /// One alert for each later season, a week before it starts, at the user's alert time.
    private func weekAheadNotifications(
        for source: NotificationSource,
        preferences: NotificationPreferences,
        now: Date
    ) -> [PlannedNotification] {
        var premieres: [Int: Date] = [:]
        for season in source.seasons {
            guard let number = season.number, number > 1,
                let components = season.premiereDate.flatMap(Episode.dateComponents(fromAirdate:)),
                let day = calendar.date(from: components)
            else { continue }
            premieres[number] = day
        }
        // A listed first episode is more exact than the season's date.
        for episode in source.episodes where Self.isLaterSeasonPremiere(episode) {
            if let season = episode.season { premieres[season] = episode.releaseDay(in: calendar) }
        }
        return premieres.compactMap { season, premiere in
            guard let weekBefore = calendar.date(byAdding: .day, value: -7, to: premiere),
                let fireDate = reminderTime(on: weekBefore, preferences: preferences), fireDate > now
            else { return nil }
            let date = formattedDate(premiere)
            let body =
                if let platform = source.platformName {
                    String(
                        localized: "One week until season \(season) on \(platform). It premieres \(date).",
                        bundle: .module,
                        locale: locale
                    )
                } else {
                    String(
                        localized: "One week until season \(season). It premieres \(date).",
                        bundle: .module,
                        locale: locale
                    )
                }
            return PlannedNotification(
                id: PlannedNotification.premiereIdentifierPrefix + "\(source.showID)-\(season)",
                showID: source.showID,
                title: source.showName,
                subtitle: "",
                body: body,
                fireDate: fireDate,
                fireComponents: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate),
                categoryIdentifier: PlannedNotification.newSeasonCategory
            )
        }
    }

    /// "Time to watch" at the planned moment, with a Mark Watched action.
    private func reminder(for plan: WatchPlan, of source: PlanReminderSource) -> PlannedNotification {
        let body =
            if let platform = source.platformName {
                String(localized: "You planned to watch this now on \(platform).", bundle: .module, locale: locale)
            } else {
                String(localized: "You planned to watch this now.", bundle: .module, locale: locale)
            }
        return PlannedNotification(
            id: PlannedNotification.planIdentifierPrefix + plan.id.uuidString,
            showID: source.showID,
            title: String(localized: "Time to watch \(source.showName)", bundle: .module, locale: locale),
            subtitle: Self.subtitle(
                code: plan.code,
                name: plan.episodeName,
                hidesName: source.hiddenEpisodeIDs.contains(plan.episodeID)
            ),
            body: body,
            fireDate: plan.date,
            fireComponents: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: plan.date),
            episodeID: plan.episodeID,
            categoryIdentifier: PlannedNotification.watchPlanCategory
        )
    }

    /// "S2 E4 · Title", or just "S2 E4" when the title would be a spoiler.
    static func subtitle(code: String?, name: String, hidesName: Bool) -> String {
        [code, name.isEmpty || hidesName ? nil : name].compactMap(\.self).joined(separator: " · ")
    }

    static func isLaterSeasonPremiere(_ episode: Episode) -> Bool {
        episode.number == 1 && (episode.season ?? 0) > 1
    }

    func fireDate(for episode: Episode, preferences: NotificationPreferences) -> Date? {
        let reminder = reminderTime(on: episode.releaseDay(in: calendar), preferences: preferences)
        switch preferences.timing {
        case .releaseDay: return reminder
        case .atRelease: return episode.hasAirtime ? episode.airstamp : reminder
        }
    }

    private func reminderTime(on day: Date, preferences: NotificationPreferences) -> Date? {
        calendar.date(
            bySettingHour: preferences.reminderHour,
            minute: preferences.reminderMinute,
            second: 0,
            of: day
        )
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
            subtitle: Self.subtitle(
                code: episode.code,
                name: episode.name,
                hidesName: source.hiddenEpisodeIDs.contains(episode.id)
            ),
            body: body(for: episode, platform: source.platformName, firingAt: fireDate),
            fireDate: fireDate,
            fireComponents: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate),
            categoryIdentifier: source.scope == .seasonPremieres ? PlannedNotification.newSeasonCategory : nil
        )
    }

    private func body(for episode: Episode, platform: String?, firingAt fireDate: Date) -> String {
        if Self.isLaterSeasonPremiere(episode), let season = episode.season {
            return premiereBody(season: season, episode: episode, platform: platform, firingAt: fireDate)
        }
        guard episode.hasAirtime else {
            return if let platform {
                String(localized: "New episode out today on \(platform).", bundle: .module, locale: locale)
            } else {
                String(localized: "New episode out today.", bundle: .module, locale: locale)
            }
        }
        let time = formattedTime(episode.airstamp)
        if episode.airstamp > fireDate {
            return if let platform {
                String(localized: "New episode today at \(time) on \(platform).", bundle: .module, locale: locale)
            } else {
                String(localized: "New episode today at \(time).", bundle: .module, locale: locale)
            }
        }
        return if let platform {
            String(
                localized: "New episode out now on \(platform). It came out at \(time).",
                bundle: .module,
                locale: locale
            )
        } else {
            String(localized: "New episode out now. It came out at \(time).", bundle: .module, locale: locale)
        }
    }

    private func premiereBody(season: Int, episode: Episode, platform: String?, firingAt fireDate: Date) -> String {
        guard episode.hasAirtime, episode.airstamp > fireDate else {
            return if let platform {
                String(localized: "Season \(season) premieres today on \(platform).", bundle: .module, locale: locale)
            } else {
                String(localized: "Season \(season) premieres today.", bundle: .module, locale: locale)
            }
        }
        let time = formattedTime(episode.airstamp)
        return if let platform {
            String(
                localized: "Season \(season) premieres today at \(time) on \(platform).",
                bundle: .module,
                locale: locale
            )
        } else {
            String(localized: "Season \(season) premieres today at \(time).", bundle: .module, locale: locale)
        }
    }

    private func formattedTime(_ date: Date) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar)
        style.timeZone = calendar.timeZone
        return date.formatted(style)
    }

    /// A `yyyy-MM-dd` date as "March 5, 2027".
    private func formattedDate(_ airdate: String) -> String {
        guard let components = Episode.dateComponents(fromAirdate: airdate),
            let date = calendar.date(from: components)
        else { return airdate }
        return formattedDate(date)
    }

    private func formattedDate(_ date: Date) -> String {
        var style = Date.FormatStyle(date: .long, time: .omitted, locale: locale, calendar: calendar)
        style.timeZone = calendar.timeZone
        return date.formatted(style)
    }
}
