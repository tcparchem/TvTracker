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

    /// Alerts for new episodes of shows being watched.
    public var isEnabled = true
    public var timing = Timing.releaseDay
    /// Hour (0-23) of the release-day alert, in the device's current time zone.
    public var reminderHour = 9
    /// Minute (0-59) of the release-day alert.
    public var reminderMinute = 0
    /// Alerts when watching or watched shows are renewed, get a new season, or premiere one.
    public var seasonAlertsEnabled = true
    /// Alerts at the time the user planned to watch an episode.
    public var planRemindersEnabled = true

    public init() {}

    // Decodes field by field so preferences saved by older versions keep their values and pick up
    // defaults for anything added since.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = NotificationPreferences()
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? defaults.isEnabled
        timing = try container.decodeIfPresent(Timing.self, forKey: .timing) ?? defaults.timing
        reminderHour = try container.decodeIfPresent(Int.self, forKey: .reminderHour) ?? defaults.reminderHour
        reminderMinute = try container.decodeIfPresent(Int.self, forKey: .reminderMinute) ?? defaults.reminderMinute
        seasonAlertsEnabled =
            try container.decodeIfPresent(Bool.self, forKey: .seasonAlertsEnabled) ?? defaults.seasonAlertsEnabled
        planRemindersEnabled =
            try container.decodeIfPresent(Bool.self, forKey: .planRemindersEnabled) ?? defaults.planRemindersEnabled
    }
}

/// Persists `NotificationPreferences` and `DisplayPreferences` in user defaults, which never leave
/// the device.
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

    public var display: DisplayPreferences {
        didSet {
            guard display != oldValue else { return }
            defaults.set(try? JSONEncoder().encode(display), forKey: Self.displayKey)
            // Alert text depends on spoiler settings.
            onChange?()
        }
    }

    static let displayKey = "displayPreferences"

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
        display =
            defaults.data(forKey: Self.displayKey).flatMap {
                try? JSONDecoder().decode(DisplayPreferences.self, from: $0)
            }
            ?? DisplayPreferences()
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(notifications), forKey: key)
    }
}
