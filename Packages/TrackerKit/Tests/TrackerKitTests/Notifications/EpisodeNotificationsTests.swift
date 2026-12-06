import Foundation
import SwiftData
import Testing

@testable import TrackerKit

@MainActor
@Suite("Preferences store")
struct PreferencesStoreTests {
    private let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "PreferencesStoreTests-\(UUID().uuidString)"))
    }

    @Test func defaultsToAlertsOnTheMorningOfRelease() {
        let preferences = PreferencesStore(defaults: defaults).notifications

        #expect(preferences.isEnabled)
        #expect(preferences.timing == .releaseDay)
        #expect(preferences.reminderHour == 9)
        #expect(preferences.reminderMinute == 0)
    }

    @Test func preferencesSavedByOlderVersionsKeepTheirValues() throws {
        let saved = #"{"isEnabled":false,"timing":"atRelease","reminderHour":7,"reminderMinute":30}"#
        defaults.set(Data(saved.utf8), forKey: "notificationPreferences")

        let preferences = PreferencesStore(defaults: defaults).notifications

        #expect(!preferences.isEnabled)
        #expect(preferences.timing == .atRelease)
        #expect(preferences.reminderHour == 7)
        #expect(preferences.reminderMinute == 30)
        #expect(preferences.seasonAlertsEnabled, "New settings start at their default")
        #expect(preferences.planRemindersEnabled)
    }

    @Test func displayPreferencesPersistAndReportChanges() {
        let store = PreferencesStore(defaults: defaults)
        var changes = 0
        store.onChange = { changes += 1 }

        store.display.hidesSpoilers = false

        #expect(changes == 1, "Alerts depend on spoiler settings")
        #expect(!PreferencesStore(defaults: defaults).display.hidesSpoilers)
    }

    @Test func persistsChangesAndReportsThem() {
        let store = PreferencesStore(defaults: defaults)
        var changes = 0
        store.onChange = { changes += 1 }

        store.notifications.timing = .atRelease
        store.notifications.timing = .atRelease

        #expect(changes == 1, "Setting the same value isn't a change")
        #expect(PreferencesStore(defaults: defaults).notifications.timing == .atRelease)
    }
}

@MainActor
@Suite("Episode notifications")
struct EpisodeNotificationsTests {
    private let container: ModelContainer
    private let center = InMemoryNotificationCenter()
    private let preferences: PreferencesStore
    private let now = Date.iso("2026-11-01T15:00:00Z")

    init() throws {
        container = try TrackerStore.makeContainer(inMemory: true)
        preferences = PreferencesStore(
            defaults: try #require(UserDefaults(suiteName: "EpisodeNotificationsTests-\(UUID().uuidString)"))
        )
    }

    private func makeNotifications(center: InMemoryNotificationCenter? = nil) -> EpisodeNotifications {
        let now = now
        return EpisodeNotifications(
            center: center ?? self.center,
            preferences: preferences,
            modelContext: container.mainContext,
            debounce: .zero,
            now: { now },
            calendar: { .gregorian(timeZone: "America/New_York") }
        )
    }

    @discardableResult
    private func insertShow(id: Int, status: WatchStatus, daysAhead: [Int]) -> TrackedShow {
        let episodes = daysAhead.map { days in
            Episode.sample(id: id * 100 + days, airstamp: now.addingTimeInterval(Double(days) * 86_400))
        }
        let show = TrackedShow(details: .sample(id: id, episodes: episodes), status: status, addedAt: now)
        container.mainContext.insert(show)
        return show
    }

    @Test func schedulesAlertsForWatchingShowsWithAlertsOn() async {
        insertShow(id: 1, status: .watching, daysAhead: [2, 9])
        insertShow(id: 2, status: .watched, daysAhead: [3])
        insertShow(id: 3, status: .watching, daysAhead: [4]).notificationsEnabled = false

        await makeNotifications().reschedule()

        #expect(center.pending.map(\.id) == ["episode-102", "episode-109"])
    }

    @Test func rescheduleReplacesStaleAlerts() async {
        let show = insertShow(id: 1, status: .watching, daysAhead: [2])
        let notifications = makeNotifications()
        await notifications.reschedule()

        show.setWatchStatus(.watched, at: now)
        await notifications.reschedule()

        #expect(center.pending.isEmpty)
    }

    @Test func turningAlertsOffRemovesThem() async {
        insertShow(id: 1, status: .watching, daysAhead: [2])
        let notifications = makeNotifications()
        await notifications.reschedule()

        preferences.notifications.isEnabled = false
        await notifications.reschedule()

        #expect(center.pending.isEmpty)
    }

    @Test func nothingIsScheduledWithoutPermission() async {
        let denied = InMemoryNotificationCenter(authorization: .denied)
        insertShow(id: 1, status: .watching, daysAhead: [2])
        let notifications = makeNotifications(center: denied)

        await notifications.reschedule()

        #expect(notifications.authorization == .denied)
        #expect(denied.pending.isEmpty)
    }

    @Test func permissionIsRequestedOnlyOnceSomethingIsWatched() async {
        let undecided = InMemoryNotificationCenter(authorization: .notDetermined)
        let notifications = makeNotifications(center: undecided)

        await notifications.requestAuthorizationIfNeeded()
        #expect(notifications.authorization == .notDetermined)

        insertShow(id: 1, status: .watching, daysAhead: [2])
        await notifications.requestAuthorizationIfNeeded()
        #expect(notifications.authorization == .authorized)
        #expect(undecided.pending.map(\.id) == ["episode-102"])
    }

    @Test func coalescedRescheduleEventuallyRuns() async throws {
        insertShow(id: 1, status: .watching, daysAhead: [2])
        let notifications = makeNotifications()

        notifications.setNeedsReschedule()
        notifications.setNeedsReschedule()
        for _ in 0..<50 where center.pending.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }

        #expect(center.pending.count == 1)
    }

    @Test func finishedShowsGetPremiereAlertsAndWatchlistShowsGetNone() async {
        let premiere = Episode.sample(id: 501, season: 2, number: 1, airstamp: now.addingTimeInterval(3 * 86_400))
        let finale = Episode.sample(id: 502, season: 1, number: 8, airstamp: now.addingTimeInterval(2 * 86_400))
        let watched = TrackedShow(
            details: .sample(id: 5, episodes: [finale, premiere]), status: .watched, addedAt: now)
        let wanted = TrackedShow(details: .sample(id: 6, episodes: [premiere]), status: .wantToWatch, addedAt: now)
        container.mainContext.insert(watched)
        container.mainContext.insert(wanted)

        await makeNotifications().reschedule()

        #expect(center.pending.map(\.id) == ["episode-501"])
    }

    @Test func newsIsDeliveredForWatchingAndWatchedShows() async {
        insertShow(id: 1, status: .watched, daysAhead: [])
        insertShow(id: 2, status: .wantToWatch, daysAhead: [])
        insertShow(id: 3, status: .watching, daysAhead: []).notificationsEnabled = false
        insertShow(id: 4, status: .watching, daysAhead: [])
        let events = (1...4).map { ShowEvent(showID: $0, showName: "Show \($0)", kind: .renewed) }

        await makeNotifications().deliver(events)

        #expect(center.pending.map(\.id).sorted() == ["season-1-renewed", "season-4-renewed"])
    }

    @Test func onlyNewsAboutFinishedShowsOffersToWatchAgain() async {
        insertShow(id: 1, status: .watched, daysAhead: [])
        insertShow(id: 2, status: .watching, daysAhead: [])
        let events = (1...2).map { ShowEvent(showID: $0, showName: "Show \($0)", kind: .renewed) }

        await makeNotifications().deliver(events)

        let categories = Dictionary(uniqueKeysWithValues: center.pending.map { ($0.showID, $0.categoryIdentifier) })
        #expect(categories == [1: PlannedNotification.newSeasonCategory, 2: nil])
    }

    @Test func weekAheadAlertsGoWhenTheShowIsWatchedAgain() async {
        let details = ShowDetails.sample(
            id: 1, seasons: [SeasonSummary(id: 20, number: 2, premiereDate: "2026-12-01")])
        let show = TrackedShow(details: details, status: .watched, addedAt: now)
        container.mainContext.insert(show)
        let notifications = makeNotifications()
        await notifications.reschedule()
        #expect(center.pending.map(\.id) == ["premiere-1-2"])

        show.setWatchStatus(.watching, at: now)
        await notifications.reschedule()

        #expect(center.pending.isEmpty)
    }

    @Test func newsRespectsTheSeasonAlertsSetting() async {
        insertShow(id: 1, status: .watched, daysAhead: [])
        preferences.notifications.seasonAlertsEnabled = false

        await makeNotifications().deliver([ShowEvent(showID: 1, showName: "Show", kind: .renewed)])

        #expect(center.pending.isEmpty)
    }

    @Test func reschedulingKeepsDeliveredNews() async {
        insertShow(id: 1, status: .watched, daysAhead: [])
        let notifications = makeNotifications()
        await notifications.deliver([ShowEvent(showID: 1, showName: "Show", kind: .renewed)])

        await notifications.reschedule()

        #expect(center.pending.map(\.id) == ["season-1-renewed"])
    }

    @Test func planRemindersCoverEveryListAndFollowPlanChanges() async throws {
        let show = insertShow(id: 4, status: .wantToWatch, daysAhead: [])
        show.notificationsEnabled = false
        let episode = Episode.sample(id: 400, airstamp: now.addingTimeInterval(-86_400))
        let plan = WatchPlan(episode: episode, date: now.addingTimeInterval(3600))
        show.watchPlans = [plan]
        let notifications = makeNotifications()

        await notifications.reschedule()
        #expect(
            center.pending.map(\.id) == ["plan-\(plan.id.uuidString)"], "Plans ignore the list and the alerts switch")

        show.watchPlans = []
        await notifications.reschedule()
        #expect(center.pending.isEmpty, "Removed plans lose their reminder")
    }
}
