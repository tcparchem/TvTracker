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

        #expect(notification.fireComponents.hour == 17)
        #expect(notification.fireComponents.minute == 30)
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
}
