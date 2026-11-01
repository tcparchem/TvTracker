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

    /// Asks for permission the first time it's useful: alerts are on and something is being watched.
    public func requestAuthorizationIfNeeded() async {
        await refreshAuthorization()
        guard authorization == .notDetermined, preferences.notifications.isEnabled, !showsWithAlerts().isEmpty else {
            return
        }
        await requestAuthorization()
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
            let sources = showsWithAlerts().map { show in
                NotificationSource(
                    showID: show.showID,
                    showName: show.name,
                    platformName: show.displayPlatformName,
                    episodes: show.knownEpisodes
                )
            }
            planned = NotificationPlanner(calendar: calendar())
                .plan(for: sources, preferences: preferences.notifications, now: now())
        } else {
            planned = []
        }

        let stale = await center.pendingIdentifiers().filter { $0.hasPrefix(PlannedNotification.identifierPrefix) }
        center.removePending(identifiers: stale)
        for notification in planned {
            do {
                try await center.add(notification)
            } catch {
                logger.error("Couldn't schedule \(notification.id): \(error.localizedDescription)")
            }
        }
    }

    /// Shows being watched with alerts turned on.
    private func showsWithAlerts() -> [TrackedShow] {
        let shows = (try? modelContext.fetch(FetchDescriptor(predicate: TrackedShow.predicate(for: .watching)))) ?? []
        return shows.filter(\.notificationsEnabled)
    }
}
