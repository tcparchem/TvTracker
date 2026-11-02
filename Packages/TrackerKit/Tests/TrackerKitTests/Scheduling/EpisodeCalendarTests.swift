import Foundation
import Testing

@testable import TrackerKit

@Suite("Episode calendar")
struct EpisodeCalendarTests {
    private let calendar = Calendar.gregorian(timeZone: "America/New_York")
    private var episodeCalendar: EpisodeCalendar { EpisodeCalendar(calendar: calendar) }
    // Thursday 5 November 2026, noon in New York.
    private let date = Date.iso("2026-11-05T17:00:00Z")

    private func day(_ value: String) -> Date {
        calendar.startOfDay(for: .iso(value + "T17:00:00Z"))
    }

    @Test func intervals() {
        let month = episodeCalendar.interval(containing: date, scope: .month)
        let week = episodeCalendar.interval(containing: date, scope: .week)
        let dayInterval = episodeCalendar.interval(containing: date, scope: .day)

        #expect(month.start == day("2026-11-01"))
        #expect(month.end == day("2026-12-01"))
        #expect(week.start == day("2026-11-01"), "en_US weeks start on Sunday")
        #expect(week.end == day("2026-11-08"))
        #expect(dayInterval.start == day("2026-11-05"))
        #expect(episodeCalendar.days(in: week).count == 7)
        #expect(episodeCalendar.days(in: month).count == 30)
    }

    @Test func steppingThroughPeriods() {
        #expect(episodeCalendar.date(byAdding: 1, of: .month, to: date) == .iso("2026-12-05T17:00:00Z"))
        #expect(episodeCalendar.date(byAdding: -1, of: .week, to: date) == .iso("2026-10-29T16:00:00Z"))
        #expect(episodeCalendar.date(byAdding: 1, of: .day, to: date) == .iso("2026-11-06T17:00:00Z"))
    }

    @Test func monthGridAlignsToTheFirstWeekday() {
        let sundayFirst = episodeCalendar.monthGrid(containing: date)
        #expect(sundayFirst.count == 35)
        #expect(sundayFirst.first == day("2026-11-01"))
        #expect(sundayFirst.compactMap(\.self).count == 30)

        var mondayCalendar = calendar
        mondayCalendar.firstWeekday = 2
        let mondayFirst = EpisodeCalendar(calendar: mondayCalendar).monthGrid(containing: date)
        #expect(mondayFirst.prefix(6).allSatisfy { $0 == nil }, "1 November 2026 is a Sunday")
        #expect(mondayFirst[6] == day("2026-11-01"))
        #expect(mondayFirst.count == 42)
    }

    @Test func weekdaySymbolsFollowTheFirstWeekday() {
        var mondayCalendar = calendar
        mondayCalendar.firstWeekday = 2
        let symbols = ["S", "M", "T", "W", "T", "F", "S"]

        #expect(episodeCalendar.orderedWeekdaySymbols(symbols) == symbols)
        #expect(
            EpisodeCalendar(calendar: mondayCalendar).orderedWeekdaySymbols(symbols) == [
                "M", "T", "W", "T", "F", "S", "S",
            ])
    }

    private struct Show {
        var name: String
        var episodes: [Episode]
        var plans: [WatchPlan] = []
    }

    private func entries(
        _ shows: [Show],
        kinds: Set<CalendarEntry<Show>.Kind> = Set(CalendarEntry<Show>.Kind.allCases)
    ) -> [Date: [CalendarEntry<Show>]] {
        episodeCalendar.entries(
            of: shows,
            episodes: \.episodes,
            plans: \.plans,
            name: \.name,
            in: episodeCalendar.interval(containing: date, scope: .month),
            kinds: kinds
        )
    }

    @Test func releasesAreGroupedByDayAndOrdered() {
        let shows = [
            Show(
                name: "Late",
                episodes: [
                    .sample(id: 1, airstamp: .iso("2026-11-06T03:00:00Z")),  // 10 PM Thursday
                    .sample(id: 2, airstamp: .iso("2026-12-03T03:00:00Z")),  // Next month
                ]
            ),
            Show(name: "Early", episodes: [.sample(id: 3, airstamp: .iso("2026-11-05T23:00:00Z"))]),
            Show(
                name: "Streaming",
                episodes: [
                    .sample(id: 4, airstamp: .iso("2026-11-05T12:00:00Z"), airdate: "2026-11-05", hasAirtime: false)
                ]
            ),
            Show(name: "Earlier Week", episodes: [.sample(id: 5, airstamp: .iso("2026-11-02T01:00:00Z"))]),
        ]

        let byDay = entries(shows)

        #expect(Set(byDay.keys) == [day("2026-11-01"), day("2026-11-05")])
        #expect(byDay[day("2026-11-05")]?.map(\.item.name) == ["Streaming", "Early", "Late"])
        #expect(byDay[day("2026-11-01")]?.map(\.episode?.id) == [5], "9 PM Sunday Eastern")
        #expect(byDay.values.joined().allSatisfy { $0.kind == .release })
    }

    @Test func plansAppearOnTheirOwnDayInTimeOrder() {
        let episode = Episode.sample(id: 7, season: 2, number: 4, airstamp: .iso("2026-10-01T02:00:00Z"))
        // Watch at 8 PM Eastern on Thursday 5 November, an old episode.
        let plan = WatchPlan(episode: episode, date: .iso("2026-11-06T01:00:00Z"))
        let shows = [
            Show(name: "Old Show", episodes: [episode], plans: [plan]),
            Show(name: "New Show", episodes: [.sample(id: 3, airstamp: .iso("2026-11-06T02:00:00Z"))]),
        ]

        let thursday = entries(shows)[day("2026-11-05")] ?? []

        #expect(thursday.map(\.kind) == [.plan, .release], "8 PM plan before the 9 PM release")
        #expect(thursday.first?.plan == plan)
        #expect(thursday.first?.episode == episode, "Plans find their episode")
        #expect(thursday.first?.episodeID == 7)
        #expect(entries(shows)[day("2026-09-30")] == nil, "The old release is outside the month")
    }

    @Test func kindsFilterReleasesAndPlans() {
        let episode = Episode.sample(id: 1, airstamp: .iso("2026-11-03T02:00:00Z"))
        let shows = [
            Show(
                name: "Show", episodes: [episode],
                plans: [WatchPlan(episode: episode, date: .iso("2026-11-08T01:00:00Z"))])
        ]

        #expect(entries(shows, kinds: [.release]).values.joined().map(\.kind) == [.release])
        #expect(entries(shows, kinds: [.plan]).values.joined().map(\.kind) == [.plan])
        #expect(entries(shows, kinds: []).isEmpty)
    }

    @Test func releaseAndPlanAtTheSameTimeListTheReleaseFirst() {
        let episode = Episode.sample(id: 1, airstamp: .iso("2026-11-06T02:00:00Z"))
        let shows = [
            Show(name: "Show", episodes: [episode], plans: [WatchPlan(episode: episode, date: episode.airstamp)])
        ]

        #expect(entries(shows)[day("2026-11-05")]?.map(\.kind) == [.release, .plan])
    }
}
