import Foundation
import OSLog
import Observation
import SwiftData

/// Keeps the scheduled episode alerts in sync with the library and the user's preferences.
@MainActor
@Observable
public final class EpisodeNotifications {
    public private(set) var authorization = NotificationAuthorization.notDetermined

    @ObservationIgnored private let center: any NotificationCenterClient
    @ObservationIgnored private let preferences: PreferencesStore
    @ObservationIgnored private let modelContext: ModelContext
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: () -> Calendar
    @ObservationIgnored private let debounce: Duration
    @ObservationIgnored private var pendingReschedule: Task<Void, Never>?
    @ObservationIgnored private let logger = Logger(subsystem: "TrackerKit", category: "Notifications")

    public init(
        center: any NotificationCenterClient,
        preferences: PreferencesStore,
        modelContext: ModelContext,
        debounce: Duration = .milliseconds(500),
        now: @escaping () -> Date = { .now },
        calendar: @escaping () -> Calendar = { .autoupdatingCurrent }
    ) {
        self.center = center
        self.preferences = preferences
        self.modelContext = modelContext
        self.debounce = debounce
        self.now = now
        self.calendar = calendar
    }

    public func refreshAuthorization() async {
        authorization = await center.authorization()
    }

    /// Asks for permission the first time it's useful: alerts are on and a show could send one.
    public func requestAuthorizationIfNeeded() async {
        await refreshAuthorization()
        let settings = preferences.notifications
        let wantsAlerts = settings.isEnabled || settings.seasonAlertsEnabled || settings.planRemindersEnabled
        guard authorization == .notDetermined, wantsAlerts, !sources().isEmpty || !reminderSources().isEmpty else {
            return
        }
        await requestAuthorization()
    }

    /// Announces renewals and new seasons right away, for shows the user watches or has watched.
    public func deliver(_ events: [ShowEvent]) async {
        guard preferences.notifications.seasonAlertsEnabled else { return }
        await refreshAuthorization()
        guard authorization == .authorized else { return }
        let planner = NotificationPlanner(calendar: calendar())
        for event in events {
            guard let show = trackedShow(id: event.showID), show.notificationsEnabled,
                show.watchStatus != .wantToWatch
            else { continue }
            var notification = planner.notification(for: event)
            if show.watchStatus == .watched {
                notification.categoryIdentifier = PlannedNotification.newSeasonCategory
            }
            do {
                try await center.add(notification)
            } catch {
                logger.error("Couldn't deliver news for show \(event.showID): \(error.localizedDescription)")
            }
        }
    }

    public func requestAuthorization() async {
        _ = await center.requestAuthorization()
        await refreshAuthorization()
        await reschedule()
    }

    /// Reschedules shortly, coalescing bursts of changes into one update.
    public func setNeedsReschedule() {
        pendingReschedule?.cancel()
        pendingReschedule = Task { [debounce] in
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled else { return }
            await reschedule()
        }
    }

    /// Replaces every pending episode alert with an up-to-date plan.
    public func reschedule() async {
        await refreshAuthorization()
        let planned: [PlannedNotification]
        if authorization == .authorized {
            planned = NotificationPlanner(calendar: calendar())
                .plan(
                    for: sources(),
                    reminders: reminderSources(),
                    preferences: preferences.notifications,
                    now: now()
                )
        } else {
            planned = []
        }

        let stale = await center.pendingIdentifiers().filter { identifier in
            PlannedNotification.scheduledPrefixes.contains { identifier.hasPrefix($0) }
        }
        center.removePending(identifiers: stale)
        for notification in planned {
            do {
                try await center.add(notification)
            } catch {
                logger.error("Couldn't schedule \(notification.id): \(error.localizedDescription)")
            }
        }
    }

    /// Shows that can send alerts: every episode of shows being watched, and new seasons of
    /// finished ones. Watchlist shows and shows with alerts turned off send none.
    private func sources() -> [NotificationSource] {
        let shows = (try? modelContext.fetch(FetchDescriptor<TrackedShow>())) ?? []
        return shows.compactMap { show in
            guard show.notificationsEnabled else { return nil }
            let scope: NotificationSource.Scope
            switch show.watchStatus {
            case .watching: scope = .allEpisodes
            case .watched: scope = .seasonPremieres
            case .wantToWatch: return nil
            }
            return NotificationSource(
                showID: show.showID,
                showName: show.name,
                platformName: show.displayPlatformName,
                episodes: show.knownEpisodes,
                scope: scope,
                hiddenEpisodeIDs: hiddenEpisodeIDs(of: show),
                seasons: show.seasons
            )
        }
    }

    /// Every show's watch plans. Plans are the user's own reminders, so they ignore the per-show
    /// alerts switch and the show's list.
    private func reminderSources() -> [PlanReminderSource] {
        let shows = (try? modelContext.fetch(FetchDescriptor<TrackedShow>())) ?? []
        return shows.filter { !$0.watchPlans.isEmpty }.map { show in
            PlanReminderSource(
                showID: show.showID,
                showName: show.name,
                platformName: show.displayPlatformName,
                plans: show.watchPlans,
                watchedEpisodeIDs: Set(show.watchedEpisodeIDs),
                hiddenEpisodeIDs: hiddenEpisodeIDs(of: show)
            )
        }
    }

    private func hiddenEpisodeIDs(of show: TrackedShow) -> Set<Int> {
        let progress = WatchProgress(episodes: show.knownEpisodes, watchedIDs: Set(show.watchedEpisodeIDs), now: now())
        return SpoilerPolicy.hiddenEpisodeIDs(in: progress, isEnabled: preferences.display.hidesSpoilers)
    }

    private func trackedShow(id: Int) -> TrackedShow? {
        var descriptor = FetchDescriptor<TrackedShow>(predicate: #Predicate { $0.showID == id })
        descriptor.fetchLimit = 1
        return (try? modelContext.fetch(descriptor))?.first
    }
}
