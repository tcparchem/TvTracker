import Foundation
import Testing

@testable import TrackerKit

@Suite("Notification planner")
struct NotificationPlannerTests {
    // Sunday 1 November 2026, 10:00 in New York.
    private let now = Date.iso("2026-11-01T15:00:00Z")
    private let planner = NotificationPlanner(
        calendar: .gregorian(timeZone: "America/New_York"),
        locale: Locale(identifier: "en_US")
    )

    private func source(_ episodes: [Episode], platform: String? = "HBO") -> NotificationSource {
        NotificationSource(showID: 7, showName: "Signal Fire", platformName: platform, episodes: episodes)
    }

    private func plan(
        _ sources: [NotificationSource],
        _ configure: (inout NotificationPreferences) -> Void = { _ in }
    ) -> [PlannedNotification] {
        var preferences = NotificationPreferences()
        configure(&preferences)
        return planner.plan(for: sources, preferences: preferences, now: now)
    }

    private func normalized(_ text: String) -> String {
        text.replacing("\u{202F}", with: " ")
    }

    @Test func defaultsAlertOnReleaseDayMorningWithTheLocalTime() throws {
        // 9 PM Eastern on Thursday 5 November.
        let episode = Episode.sample(id: 42, season: 1, number: 7, airstamp: .iso("2026-11-06T02:00:00Z"))

        let notification = try #require(plan([source([episode])]).first)

        #expect(notification.id == "episode-42")
        #expect(notification.showID == 7)
        #expect(notification.title == "Signal Fire")
        #expect(notification.subtitle == "S1 E7 · Episode 42")
        #expect(normalized(notification.body) == "New episode today at 9:00 PM on HBO.")
        #expect(notification.fireDate == .iso("2026-11-05T14:00:00Z"), "9 AM Eastern")
        #expect(notification.fireComponents == DateComponents(year: 2026, month: 11, day: 5, hour: 9, minute: 0))
    }

    @Test func customReminderTime() throws {
        let episode = Episode.sample(airstamp: .iso("2026-11-06T02:00:00Z"))

        let notification = try #require(
            plan([source([episode])]) {
                $0.reminderHour = 17; $0.reminderMinute = 30
            }.first)

        #expect(notification.fireComponents?.hour == 17)
        #expect(notification.fireComponents?.minute == 30)
    }

    @Test func earlyReleasesSayTheyAreAlreadyOut() throws {
        // 3 AM Eastern drop, before the 9 AM alert.
        let episode = Episode.sample(airstamp: .iso("2026-11-06T08:00:00Z"))

        let notification = try #require(plan([source([episode], platform: "Netflix")]).first)

        #expect(normalized(notification.body) == "New episode out now on Netflix. It came out at 3:00 AM.")
    }

    @Test func dateOnlyReleases() throws {
        let episode = Episode.sample(airstamp: .iso("2026-11-06T12:00:00Z"), airdate: "2026-11-06", hasAirtime: false)

        let withPlatform = try #require(plan([source([episode], platform: "Apple TV")]).first)
        let withoutPlatform = try #require(plan([source([episode], platform: nil)]).first)

        #expect(withPlatform.body == "New episode out today on Apple TV.")
        #expect(withoutPlatform.body == "New episode out today.")
        #expect(withPlatform.fireComponents == DateComponents(year: 2026, month: 11, day: 6, hour: 9, minute: 0))
    }

    @Test func atReleaseTimingFiresWhenTheEpisodeAirs() throws {
        let timed = Episode.sample(id: 1, airstamp: .iso("2026-11-06T02:00:00Z"))
        let dateOnly = Episode.sample(
            id: 2, airstamp: .iso("2026-11-07T12:00:00Z"), airdate: "2026-11-07", hasAirtime: false)

        let notifications = plan([source([timed, dateOnly])]) { $0.timing = .atRelease }

        #expect(notifications.map(\.fireDate) == [.iso("2026-11-06T02:00:00Z"), .iso("2026-11-07T14:00:00Z")])
        #expect(normalized(notifications[0].body) == "New episode out now on HBO. It came out at 9:00 PM.")
    }

    @Test func pastAlertsAndDisabledPreferencesScheduleNothing() {
        let aired = Episode.sample(id: 1, airstamp: .iso("2026-10-30T02:00:00Z"))
        // Releases tonight, but this morning's alert time has already passed.
        let tonight = Episode.sample(id: 2, airstamp: .iso("2026-11-02T02:00:00Z"))

        #expect(plan([source([aired, tonight])]).isEmpty)
        #expect(plan([source([.sample(airstamp: .iso("2026-11-10T02:00:00Z"))])]) { $0.isEnabled = false }.isEmpty)
    }

    @Test func keepsOnlyTheSoonestAlertsWithinTheSystemLimit() {
        let episodes = (1...80).map { index in
            Episode.sample(id: index, airstamp: now.addingTimeInterval(Double(index) * 86_400))
        }

        let notifications = plan([source(episodes.reversed())])

        #expect(notifications.count == NotificationPlanner.maximumPending)
        #expect(notifications.map(\.id) == (1...60).map { "episode-\($0)" })
    }

    @Test func finishedShowsOnlyAlertForLaterSeasonPremieres() {
        let finale = Episode.sample(id: 1, season: 2, number: 8, airstamp: .iso("2026-11-03T02:00:00Z"))
        let premiere = Episode.sample(id: 2, season: 3, number: 1, airstamp: .iso("2026-11-10T02:00:00Z"))
        let pilot = Episode.sample(id: 3, season: 1, number: 1, airstamp: .iso("2026-11-12T02:00:00Z"))
        var watched = source([finale, premiere, pilot])
        watched.scope = .seasonPremieres

        let notifications = plan([watched])

        #expect(notifications.map(\.id) == ["premiere-7-3", "episode-2"])
        #expect(normalized(notifications[1].body) == "Season 3 premieres today at 9:00 PM on HBO.")
        #expect(notifications[1].categoryIdentifier == PlannedNotification.newSeasonCategory)
        #expect(plan([watched]) { $0.seasonAlertsEnabled = false }.isEmpty)
        #expect(plan([watched]) { $0.isEnabled = false }.count == 2, "Episode alerts don't control premieres")
    }

    @Test func finishedShowsAlertAWeekBeforeANewSeason() throws {
        // 9 PM Eastern on Monday 16 November.
        let premiere = Episode.sample(id: 2, season: 3, number: 1, airstamp: .iso("2026-11-17T02:00:00Z"))
        var watched = source([premiere], platform: "Hulu")
        watched.scope = .seasonPremieres

        let notification = try #require(plan([watched]).first)

        #expect(notification.id == "premiere-7-3")
        #expect(notification.title == "Signal Fire")
        #expect(notification.body == "One week until season 3 on Hulu. It premieres November 16, 2026.")
        #expect(notification.fireComponents == DateComponents(year: 2026, month: 11, day: 9, hour: 9, minute: 0))
        #expect(notification.categoryIdentifier == PlannedNotification.newSeasonCategory)
    }

    @Test func aDatedSeasonWithoutEpisodesStillAlertsAWeekBefore() throws {
        var watched = source([], platform: nil)
        watched.scope = .seasonPremieres
        watched.seasons = [
            SeasonSummary(id: 10, number: 1, premiereDate: "2027-01-01"),
            SeasonSummary(id: 20, number: 2, premiereDate: "2026-11-20"),
            SeasonSummary(id: 30, number: 3),
        ]

        let notifications = plan([watched])

        #expect(notifications.map(\.id) == ["premiere-7-2"], "Only dated later seasons")
        #expect(notifications.first?.body == "One week until season 2. It premieres November 20, 2026.")
        #expect(notifications.first?.fireDate == .iso("2026-11-13T14:00:00Z"))
    }

    @Test func noWeekAheadAlertForWatchingShowsOrWhenLessThanAWeekIsLeft() {
        let soon = Episode.sample(id: 2, season: 3, number: 1, airstamp: .iso("2026-11-06T02:00:00Z"))
        let later = Episode.sample(id: 3, season: 4, number: 1, airstamp: .iso("2026-11-20T02:00:00Z"))
        var watched = source([soon])
        watched.scope = .seasonPremieres

        #expect(plan([watched]).map(\.id) == ["episode-2"])
        #expect(plan([source([later])]).map(\.id) == ["episode-3"])
        #expect(plan([source([later])]).first?.categoryIdentifier == nil)
    }

    @Test func premiereWordingForWatchingShowsToo() throws {
        let streamingPremiere = Episode.sample(
            season: 2,
            number: 1,
            airstamp: .iso("2026-11-06T12:00:00Z"),
            airdate: "2026-11-06",
            hasAirtime: false
        )

        let notification = try #require(plan([source([streamingPremiere], platform: "Apple TV")]).first)

        #expect(notification.body == "Season 2 premieres today on Apple TV.")
    }

    @Test func newsIsDeliveredRightAway() {
        func body(_ kind: ShowEvent.Kind) -> PlannedNotification {
            planner.notification(for: ShowEvent(showID: 7, showName: "Severance", kind: kind))
        }

        let dated = body(.newSeason(number: 3, premiereDate: "2027-03-05"))
        #expect(dated.title == "Severance")
        #expect(dated.body == "Season 3 is coming March 5, 2027.")
        #expect(dated.fireComponents == nil)
        #expect(dated.id == "season-7-3-announced")
        #expect(!dated.id.hasPrefix(PlannedNotification.identifierPrefix), "Rescheduling must not remove news")

        #expect(body(.newSeason(number: 3, premiereDate: nil)).body == "Renewed for season 3.")
        #expect(
            body(.premiereScheduled(season: 3, premiereDate: "2027-01-10")).body
                == "Season 3 premieres January 10, 2027.")
        #expect(body(.renewed).body == "Renewed! More episodes are on the way.")
    }

    // MARK: - Plan reminders

    private func reminderSource(_ plans: [WatchPlan], watched: Set<Int> = []) -> PlanReminderSource {
        PlanReminderSource(
            showID: 9, showName: "Glass Orchard", platformName: "BBC One", plans: plans, watchedEpisodeIDs: watched)
    }

    private var plannedEpisode: Episode {
        .sample(id: 77, season: 2, number: 4, airstamp: .iso("2026-09-01T02:00:00Z"))
    }

    @Test func remindersFireAtThePlannedTimeWithAMarkWatchedAction() throws {
        let plan = WatchPlan(episode: plannedEpisode, date: .iso("2026-11-03T01:00:00Z"))

        let notification = try #require(
            planner.plan(for: [], reminders: [reminderSource([plan])], preferences: NotificationPreferences(), now: now)
                .first)

        #expect(notification.id == "plan-\(plan.id.uuidString)")
        #expect(notification.title == "Time to watch Glass Orchard")
        #expect(notification.subtitle == "S2 E4 · Episode 77")
        #expect(notification.body == "You planned to watch this now on BBC One.")
        #expect(notification.fireDate == plan.date)
        #expect(notification.fireComponents == DateComponents(year: 2026, month: 11, day: 2, hour: 20, minute: 0))
        #expect(notification.episodeID == 77)
        #expect(notification.categoryIdentifier == PlannedNotification.watchPlanCategory)
    }

    @Test func noRemindersForPastPlansWatchedEpisodesOrWhenTurnedOff() {
        let past = WatchPlan(episode: plannedEpisode, date: .iso("2026-10-31T01:00:00Z"))
        let future = WatchPlan(episode: plannedEpisode, date: .iso("2026-11-03T01:00:00Z"))
        var turnedOff = NotificationPreferences()
        turnedOff.planRemindersEnabled = false

        #expect(
            planner.plan(for: [], reminders: [reminderSource([past])], preferences: NotificationPreferences(), now: now)
                .isEmpty)
        #expect(
            planner.plan(
                for: [], reminders: [reminderSource([future], watched: [77])], preferences: NotificationPreferences(),
                now: now
            ).isEmpty)
        #expect(planner.plan(for: [], reminders: [reminderSource([future])], preferences: turnedOff, now: now).isEmpty)
    }

    @Test func remindersAndEpisodeAlertsShareTheLimitInTimeOrder() {
        let episodeAlert = Episode.sample(id: 1, airstamp: .iso("2026-11-04T02:00:00Z"))
        let plan = WatchPlan(episode: plannedEpisode, date: .iso("2026-11-03T01:00:00Z"))

        let notifications = planner.plan(
            for: [source([episodeAlert])],
            reminders: [reminderSource([plan])],
            preferences: NotificationPreferences(),
            now: now
        )

        #expect(notifications.map(\.id) == ["plan-\(plan.id.uuidString)", "episode-1"])
    }

    @Test func spoilerTitlesAreLeftOutOfAlerts() throws {
        let episode = Episode.sample(id: 42, season: 1, number: 7, airstamp: .iso("2026-11-06T02:00:00Z"))
        var hidden = source([episode])
        hidden.hiddenEpisodeIDs = [42]
        let plan = WatchPlan(episode: episode, date: .iso("2026-11-03T01:00:00Z"))
        var reminder = reminderSource([plan])
        reminder.hiddenEpisodeIDs = [42]

        let notifications = planner.plan(
            for: [hidden], reminders: [reminder], preferences: NotificationPreferences(), now: now)

        #expect(notifications.map(\.subtitle) == ["S1 E7", "S1 E7"])
    }
}
