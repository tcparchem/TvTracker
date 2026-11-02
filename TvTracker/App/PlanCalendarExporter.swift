import EventKit
import OSLog
import Observation
import SwiftData
import TrackerKit
import UIKit

/// Copies watch plans into a "TV Tracker" calendar in the Calendar app and keeps them in step.
@Observable
final class PlanCalendarExporter {
    enum Access: Equatable {
        case notDetermined
        case granted
        case denied
    }

    static let enabledKey = "calendarExport.enabled"
    static let calendarIDKey = "calendarExport.calendarIdentifier"

    /// `false` in builds without a real calendar, such as UI tests.
    let isSupported: Bool
    private(set) var isEnabled: Bool
    private(set) var access: Access
    private(set) var lastError: String?

    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private let modelContext: ModelContext
    @ObservationIgnored private let preferences: PreferencesStore
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var pendingSync: Task<Void, Never>?
    @ObservationIgnored private let logger = Logger(subsystem: "TvTracker", category: "CalendarExport")

    init(modelContext: ModelContext, preferences: PreferencesStore, defaults: UserDefaults, isSupported: Bool) {
        self.modelContext = modelContext
        self.preferences = preferences
        self.defaults = defaults
        self.isSupported = isSupported
        isEnabled = isSupported && defaults.bool(forKey: Self.enabledKey)
        access = Self.currentAccess()
    }

    /// Turns the export on (asking for calendar access first) or off (removing the plan events).
    func setEnabled(_ enabled: Bool) async {
        guard isSupported else { return }
        if enabled {
            let granted = (try? await store.requestFullAccessToEvents()) ?? false
            access = Self.currentAccess()
            guard granted else {
                isEnabled = false
                return
            }
            isEnabled = true
            defaults.set(true, forKey: Self.enabledKey)
            sync()
        } else {
            isEnabled = false
            defaults.set(false, forKey: Self.enabledKey)
            removePlanEvents()
        }
    }

    /// Syncs shortly, coalescing bursts of changes into one update.
    func setNeedsSync() {
        guard isEnabled else { return }
        pendingSync?.cancel()
        pendingSync = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.sync()
        }
    }

    /// Makes the calendar match the plans from 30 days ago to 2 years ahead.
    func sync() {
        guard isEnabled, access == .granted, let calendar = appCalendar() else { return }
        let window = Self.window()
        let shows = (try? modelContext.fetch(FetchDescriptor<TrackedShow>())) ?? []
        let sources = shows.filter { !$0.watchPlans.isEmpty }.map { show in
            let progress = WatchProgress(
                episodes: show.knownEpisodes, watchedIDs: Set(show.watchedEpisodeIDs), now: .now)
            return CalendarPlanSource(
                showName: show.name,
                platformName: show.displayPlatformName,
                plans: show.watchPlans,
                runtimes: Dictionary(
                    show.knownEpisodes.compactMap { episode in episode.runtimeMinutes.map { (episode.id, $0) } },
                    uniquingKeysWith: { first, _ in first }
                ),
                hiddenEpisodeIDs: SpoilerPolicy.hiddenEpisodeIDs(
                    in: progress,
                    isEnabled: preferences.display.hidesSpoilers
                )
            )
        }
        let events = store.events(
            matching: store.predicateForEvents(withStart: window.start, end: window.end, calendars: [calendar])
        )
        let existing = events.map { event in
            ExistingCalendarEvent(
                identifier: event.eventIdentifier,
                planID: CalendarSync.planID(from: event.url),
                title: event.title ?? "",
                notes: event.notes ?? "",
                start: event.startDate,
                end: event.endDate
            )
        }
        let byIdentifier = Dictionary(events.map { ($0.eventIdentifier, $0) }, uniquingKeysWith: { first, _ in first })
        do {
            for action in CalendarSync.actions(
                desired: CalendarSync.drafts(for: sources, in: window), existing: existing)
            {
                switch action {
                case .create(let draft):
                    let event = EKEvent(eventStore: store)
                    event.calendar = calendar
                    apply(draft, to: event)
                    try store.save(event, span: .thisEvent, commit: false)
                case .update(let identifier, let draft):
                    guard let event = byIdentifier[identifier] else { continue }
                    apply(draft, to: event)
                    try store.save(event, span: .thisEvent, commit: false)
                case .delete(let identifier):
                    guard let event = byIdentifier[identifier] else { continue }
                    try store.remove(event, span: .thisEvent, commit: false)
                }
            }
            try store.commit()
            lastError = nil
        } catch {
            store.reset()
            lastError = error.localizedDescription
            logger.error("Couldn't update the calendar: \(error.localizedDescription)")
        }
    }

    private func apply(_ draft: CalendarEventDraft, to event: EKEvent) {
        event.title = draft.title
        event.notes = draft.notes
        event.startDate = draft.start
        event.endDate = draft.end
        event.url = draft.url
    }

    /// Removes every plan event, keeping events the user made in the calendar.
    private func removePlanEvents() {
        guard access == .granted, let calendar = appCalendar(create: false) else { return }
        let window = Self.window()
        let events = store.events(
            matching: store.predicateForEvents(withStart: window.start, end: window.end, calendars: [calendar])
        )
        for event in events where CalendarSync.planID(from: event.url) != nil {
            try? store.remove(event, span: .thisEvent, commit: false)
        }
        try? store.commit()
    }

    /// The app's calendar: the one it made before, else one with its title, else a new one in
    /// iCloud when available.
    private func appCalendar(create: Bool = true) -> EKCalendar? {
        if let identifier = defaults.string(forKey: Self.calendarIDKey),
            let calendar = store.calendar(withIdentifier: identifier)
        {
            return calendar
        }
        if let calendar = store.calendars(for: .event).first(where: { $0.title == CalendarSync.calendarTitle }) {
            defaults.set(calendar.calendarIdentifier, forKey: Self.calendarIDKey)
            return calendar
        }
        guard create else { return nil }
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.title = CalendarSync.calendarTitle
        calendar.cgColor = UIColor.systemBlue.cgColor
        let sources = store.sources
        calendar.source =
            sources.first { $0.sourceType == .calDAV && $0.title == "iCloud" }
            ?? store.defaultCalendarForNewEvents?.source
            ?? sources.first { $0.sourceType == .local }
        do {
            try store.saveCalendar(calendar, commit: true)
            defaults.set(calendar.calendarIdentifier, forKey: Self.calendarIDKey)
            return calendar
        } catch {
            lastError = error.localizedDescription
            logger.error("Couldn't create the calendar: \(error.localizedDescription)")
            return nil
        }
    }

    private static func window() -> DateInterval {
        let now = Date.now
        return DateInterval(start: now.addingTimeInterval(-30 * 86_400), end: now.addingTimeInterval(2 * 365 * 86_400))
    }

    private static func currentAccess() -> Access {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .granted
        case .notDetermined: .notDetermined
        default: .denied
        }
    }
}
