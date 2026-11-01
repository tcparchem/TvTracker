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

    @Test func occurrencesAreGroupedByDayAndOrdered() {
        struct Show {
            var name: String
            var episodes: [Episode]
        }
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

        let byDay = episodeCalendar.occurrences(
            of: shows,
            episodes: \.episodes,
            name: \.name,
            in: episodeCalendar.interval(containing: date, scope: .month)
        )

        #expect(Set(byDay.keys) == [day("2026-11-01"), day("2026-11-05")])
        #expect(byDay[day("2026-11-05")]?.map(\.item.name) == ["Streaming", "Early", "Late"])
        #expect(byDay[day("2026-11-01")]?.map(\.episode.id) == [5], "9 PM Sunday Eastern")
    }
}
