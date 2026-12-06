import Foundation
import UserNotifications

public enum NotificationAuthorization: Sendable, Equatable {
    case notDetermined
    case denied
    case authorized
}

/// The parts of `UNUserNotificationCenter` the app uses, so tests can substitute a fake.
public protocol NotificationCenterClient: Sendable {
    func authorization() async -> NotificationAuthorization
    func requestAuthorization() async -> Bool
    func pendingIdentifiers() async -> [String]
    func add(_ notification: PlannedNotification) async throws
    func removePending(identifiers: [String])
}

/// The real notification center.
public struct SystemNotificationCenter: NotificationCenterClient {
    public static let showIDKey = "showID"
    public static let episodeIDKey = "episodeID"
    /// The action on watch plan reminders that marks the episode watched.
    public static let markWatchedAction = "MARK_WATCHED"
    /// The action on alerts about a finished show that moves it back to watching.
    public static let watchSeasonAction = "WATCH_SEASON"

    public init() {}

    /// Registers the actions that alerts can have. Call once at launch.
    public func registerCategories() {
        let markWatched = UNNotificationAction(
            identifier: Self.markWatchedAction,
            title: String(localized: "Mark Watched", bundle: .module),
            options: [],
            icon: UNNotificationActionIcon(systemImageName: "checkmark.circle")
        )
        let watchPlan = UNNotificationCategory(
            identifier: PlannedNotification.watchPlanCategory,
            actions: [markWatched],
            intentIdentifiers: []
        )
        let watchSeason = UNNotificationAction(
            identifier: Self.watchSeasonAction,
            title: String(localized: "Watch New Season", bundle: .module),
            options: [],
            icon: UNNotificationActionIcon(systemImageName: "play.circle")
        )
        let newSeason = UNNotificationCategory(
            identifier: PlannedNotification.newSeasonCategory,
            actions: [watchSeason],
            intentIdentifiers: []
        )
        center.setNotificationCategories([watchPlan, newSeason])
    }

    private var center: UNUserNotificationCenter { .current() }

    public func authorization() async -> NotificationAuthorization {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: .notDetermined
        case .denied: .denied
        case .authorized, .provisional, .ephemeral: .authorized
        @unknown default: .denied
        }
    }

    public func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    public func pendingIdentifiers() async -> [String] {
        await center.pendingNotificationRequests().map(\.identifier)
    }

    public func add(_ notification: PlannedNotification) async throws {
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.subtitle = notification.subtitle
        content.body = notification.body
        content.sound = .default
        content.threadIdentifier = "show-\(notification.showID)"
        var userInfo: [String: Int] = [Self.showIDKey: notification.showID]
        if let episodeID = notification.episodeID { userInfo[Self.episodeIDKey] = episodeID }
        content.userInfo = userInfo
        if let category = notification.categoryIdentifier { content.categoryIdentifier = category }
        // A request without a trigger is delivered right away.
        let trigger = notification.fireComponents.map {
            UNCalendarNotificationTrigger(dateMatching: $0, repeats: false)
        }
        try await center.add(UNNotificationRequest(identifier: notification.id, content: content, trigger: trigger))
    }

    public func removePending(identifiers: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }
}
