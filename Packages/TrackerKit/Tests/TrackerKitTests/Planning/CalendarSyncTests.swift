import Foundation
import Testing

@testable import TrackerKit

@Suite("Calendar sync")
struct CalendarSyncTests {
    private let now = Date.iso("2026-11-01T12:00:00Z")
    private var window: DateInterval {
        DateInterval(start: now.addingTimeInterval(-30 * 86_400), duration: 365 * 86_400)
    }
    private let episode = Episode.sample(id: 7, season: 2, number: 4, airstamp: .iso("2026-09-01T02:00:00Z"))

    private func source(
        _ plans: [WatchPlan],
        platform: String? = "Hulu",
        runtimes: [Int: Int] = [:],
        hidden: Set<Int> = []
    ) -> CalendarPlanSource {
        CalendarPlanSource(
            showName: "Harbor City", platformName: platform, plans: plans, runtimes: runtimes, hiddenEpisodeIDs: hidden)
    }

    @Test func planURLsRoundTrip() {
        let id = UUID()

        #expect(CalendarSync.planID(from: CalendarSync.url(for: id)) == id)
        #expect(CalendarSync.planID(from: URL(string: "https://example.com/plan/\(id.uuidString)")) == nil)
        #expect(CalendarSync.planID(from: nil) == nil)
    }

    @Test func draftsDescribeThePlan() throws {
        let plan = WatchPlan(episode: episode, date: now.addingTimeInterval(86_400))

        let draft = try #require(CalendarSync.drafts(for: [source([plan], runtimes: [7: 45])], in: window).first)

        #expect(draft.planID == plan.id)
        #expect(draft.title == "Harbor City · S2 E4")
        #expect(draft.notes == "S2 E4 · Episode 7\nWatch on Hulu\nPlanned in TV Tracker")
        #expect(draft.start == plan.date)
        #expect(draft.end == plan.date.addingTimeInterval(45 * 60), "Lasts as long as the episode")
        #expect(draft.url == CalendarSync.url(for: plan.id))
    }

    @Test func draftsHideSpoilersAndUseADefaultLength() throws {
        let plan = WatchPlan(episode: episode, date: now.addingTimeInterval(86_400))

        let draft = try #require(
            CalendarSync.drafts(for: [source([plan], platform: nil, hidden: [7])], in: window).first)

        #expect(draft.notes == "S2 E4\nPlanned in TV Tracker")
        #expect(draft.end.timeIntervalSince(draft.start) == CalendarSync.defaultDuration)
    }

    @Test func plansOutsideTheWindowAreSkipped() {
        let old = WatchPlan(episode: episode, date: now.addingTimeInterval(-60 * 86_400))

        #expect(CalendarSync.drafts(for: [source([old])], in: window).isEmpty)
    }

    @Test func actionsCreateUpdateAndDelete() throws {
        let kept = WatchPlan(episode: episode, date: now)
        let moved = WatchPlan(episode: episode, date: now.addingTimeInterval(3600))
        let added = WatchPlan(episode: episode, date: now.addingTimeInterval(7200))
        let drafts = CalendarSync.drafts(for: [source([kept, moved, added])], in: window)
        func existing(_ id: String, _ draft: CalendarEventDraft, start: Date? = nil) -> ExistingCalendarEvent {
            ExistingCalendarEvent(
                identifier: id,
                planID: draft.planID,
                title: draft.title,
                notes: draft.notes,
                start: start ?? draft.start,
                end: draft.end
            )
        }
        let removedPlan = UUID()
        let events = [
            existing("a", drafts[0]),
            existing("b", drafts[1], start: now.addingTimeInterval(-3600)),
            ExistingCalendarEvent(identifier: "c", planID: removedPlan, title: "Old", notes: "", start: now, end: now),
            ExistingCalendarEvent(identifier: "d", planID: nil, title: "Dinner", notes: "", start: now, end: now),
        ]

        let actions = CalendarSync.actions(desired: drafts, existing: events)

        #expect(actions.contains(.update(identifier: "b", drafts[1])), "Moved plan")
        #expect(actions.contains(.create(drafts[2])), "New plan")
        #expect(actions.contains(.delete(identifier: "c")), "Removed plan")
        #expect(actions.count == 3, "Unchanged plans and the user's own events are left alone")
    }

    @Test func duplicatesFromTwoDevicesAreRemoved() {
        let plan = WatchPlan(episode: episode, date: now)
        let draft = CalendarSync.drafts(for: [source([plan])], in: window)
        let copy = { (id: String) in
            ExistingCalendarEvent(
                identifier: id, planID: plan.id, title: draft[0].title, notes: draft[0].notes, start: draft[0].start,
                end: draft[0].end)
        }

        let actions = CalendarSync.actions(desired: draft, existing: [copy("z"), copy("a")])

        #expect(actions == [.delete(identifier: "z")], "Every device keeps the same copy")
    }
}
