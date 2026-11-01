import Foundation
import Observation

/// How and when the user wants to hear about new episodes.
public struct NotificationPreferences: Codable, Equatable, Sendable {
    public enum Timing: String, Codable, CaseIterable, Identifiable, Sendable {
        /// One alert on release day at `reminderTime`, saying when the episode comes out.
        case releaseDay
        /// An alert the moment the episode airs; date-only releases use `reminderTime`.
        case atRelease

        public var id: Self { self }
    }

    public var isEnabled = true
    public var timing = Timing.releaseDay
    /// Hour (0-23) of the release-day alert, in the device's current time zone.
    public var reminderHour = 9
    /// Minute (0-59) of the release-day alert.
    public var reminderMinute = 0

    public init() {}
}

/// Persists `NotificationPreferences` in user defaults, which never leave the device.
@MainActor
@Observable
public final class PreferencesStore {
    public var notifications: NotificationPreferences {
        didSet {
            guard notifications != oldValue else { return }
            save()
            onChange?()
        }
    }

    /// Called after the preferences change, such as to reschedule notifications.
    @ObservationIgnored public var onChange: (() -> Void)?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let key: String

    public init(defaults: UserDefaults = .standard, key: String = "notificationPreferences") {
        self.defaults = defaults
        self.key = key
        notifications =
            defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(NotificationPreferences.self, from: $0) }
            ?? NotificationPreferences()
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(notifications), forKey: key)
    }
}
