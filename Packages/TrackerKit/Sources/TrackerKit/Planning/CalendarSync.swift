import Foundation

/// A calendar event the app wants for one watch plan.
public struct CalendarEventDraft: Equatable, Sendable {
    public var planID: UUID
    public var title: String
    public var notes: String
    public var start: Date
    public var end: Date

    public init(planID: UUID, title: String, notes: String, start: Date, end: Date) {
        self.planID = planID
        self.title = title
        self.notes = notes
        self.start = start
        self.end = end
    }

    /// Marks the event as this plan's, so any device can find it again.
    public var url: URL { CalendarSync.url(for: planID) }
}

/// An event already in the app's calendar.
public struct ExistingCalendarEvent: Equatable, Sendable {
    public var identifier: String
    /// The plan the event belongs to, or `nil` for events the user made.
    public var planID: UUID?
    public var title: String
    public var notes: String
    public var start: Date
    public var end: Date

    public init(identifier: String, planID: UUID?, title: String, notes: String, start: Date, end: Date) {
        self.identifier = identifier
        self.planID = planID
        self.title = title
        self.notes = notes
        self.start = start
        self.end = end
    }
}

public enum CalendarSyncAction: Equatable, Sendable {
    case create(CalendarEventDraft)
    case update(identifier: String, CalendarEventDraft)
    case delete(identifier: String)
}

/// A show's plans, for building calendar events.
public struct CalendarPlanSource: Sendable {
    public var showName: String
    public var platformName: String?
    public var plans: [WatchPlan]
    /// Runtimes in minutes by episode, for event lengths.
    public var runtimes: [Int: Int]
    /// Episodes whose titles would be spoilers.
    public var hiddenEpisodeIDs: Set<Int>

    public init(
        showName: String,
        platformName: String?,
        plans: [WatchPlan],
        runtimes: [Int: Int],
        hiddenEpisodeIDs: Set<Int>
    ) {
        self.showName = showName
        self.platformName = platformName
        self.plans = plans
        self.runtimes = runtimes
        self.hiddenEpisodeIDs = hiddenEpisodeIDs
    }
}

/// Keeps the app's calendar in step with watch plans. Pure, so it's easy to test.
public enum CalendarSync {
    public static let calendarTitle = "TV Tracker"
    static let urlScheme = "tvtracker"
    /// The length of an event when the episode's runtime is unknown.
    public static let defaultDuration: TimeInterval = 60 * 60

    public static func url(for planID: UUID) -> URL {
        URL(string: "\(urlScheme)://plan/\(planID.uuidString)")!
    }

    /// The plan an event belongs to, from the URL the app gave it.
    public static func planID(from url: URL?) -> UUID? {
        guard let url, url.scheme == urlScheme, url.host() == "plan" else { return nil }
        return UUID(uuidString: url.lastPathComponent)
    }

    /// The events the app wants, one per plan in `window`.
    public static func drafts(for sources: [CalendarPlanSource], in window: DateInterval) -> [CalendarEventDraft] {
        sources.flatMap { source in
            source.plans.filter { window.contains($0.date) }.map { plan in
                let minutes = source.runtimes[plan.episodeID]
                let episode = [
                    plan.code,
                    plan.episodeName.isEmpty || source.hiddenEpisodeIDs.contains(plan.episodeID)
                        ? nil : plan.episodeName,
                ].compactMap(\.self).joined(separator: " · ")
                var notes = [episode]
                if let platform = source.platformName {
                    notes.append(String(localized: "Watch on \(platform)", bundle: .module))
                }
                notes.append(String(localized: "Planned in TV Tracker", bundle: .module))
                return CalendarEventDraft(
                    planID: plan.id,
                    title: [source.showName, plan.code].compactMap(\.self).joined(separator: " · "),
                    notes: notes.filter { !$0.isEmpty }.joined(separator: "\n"),
                    start: plan.date,
                    end: plan.date.addingTimeInterval(minutes.map { TimeInterval($0 * 60) } ?? defaultDuration)
                )
            }
        }
    }

    /// What to change so the calendar matches `desired`. Events the user made are left alone, and
    /// duplicates that two devices created for one plan are removed.
    public static func actions(desired: [CalendarEventDraft], existing: [ExistingCalendarEvent]) -> [CalendarSyncAction]
    {
        var actions: [CalendarSyncAction] = []
        var byPlan: [UUID: ExistingCalendarEvent] = [:]
        for event in existing.sorted(by: { $0.identifier < $1.identifier }) {
            guard let planID = event.planID else { continue }
            if byPlan[planID] == nil {
                byPlan[planID] = event
            } else {
                actions.append(.delete(identifier: event.identifier))
            }
        }
        let wanted = Set(desired.map(\.planID))
        for draft in desired {
            guard let event = byPlan[draft.planID] else {
                actions.append(.create(draft))
                continue
            }
            if event.title != draft.title || event.notes != draft.notes || event.start != draft.start
                || event.end != draft.end
            {
                actions.append(.update(identifier: event.identifier, draft))
            }
        }
        for (planID, event) in byPlan where !wanted.contains(planID) {
            actions.append(.delete(identifier: event.identifier))
        }
        return actions
    }
}
