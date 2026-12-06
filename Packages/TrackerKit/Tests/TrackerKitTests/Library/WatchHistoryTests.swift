import Foundation
import Testing

@testable import TrackerKit

@Suite("Watch history")
struct WatchHistoryTests {
    private let calendar = Calendar.gregorian(timeZone: "America/New_York")

    @Test func yearsAreDistinctAndNewestFirst() {
        let dates: [Date] = [
            .iso("2024-03-01T12:00:00Z"),
            .iso("2026-11-01T12:00:00Z"),
            .iso("2024-12-31T12:00:00Z"),
            .iso("2025-06-01T12:00:00Z"),
        ]

        #expect(WatchHistory.years(of: dates, calendar: calendar) == [2026, 2025, 2024])
        #expect(WatchHistory.years(of: [], calendar: calendar).isEmpty)
    }

    @Test func showsSortByFinishDateOrName() {
        let shows: [(name: String, finished: Date)] = [
            ("Ember", .iso("2025-03-01T12:00:00Z")),
            ("copper", .iso("2026-11-01T12:00:00Z")),
            ("Atlas", .iso("2024-06-01T12:00:00Z")),
        ]
        func names(_ order: WatchedOrder) -> [String] {
            WatchHistory.sorted(shows, by: order, finishedAt: \.finished, name: \.name).map(\.name)
        }

        #expect(names(.recentlyFinished) == ["copper", "Ember", "Atlas"])
        #expect(names(.name) == ["Atlas", "copper", "Ember"], "Case doesn't matter")
    }

    @Test func finishDatesNameTheYearOnlyWhenItIsNotThisOne() {
        let formatter = ReleaseFormatter(
            calendar: calendar, locale: Locale(identifier: "en_US"), now: .iso("2026-12-05T12:00:00Z"))

        #expect(formatter.finishDate(.iso("2026-11-02T03:00:00Z")) == "Nov 1")
        #expect(formatter.finishDate(.iso("2025-03-09T12:00:00Z")) == "Mar 9, 2025")
    }

    @Test func yearsFollowTheLocalTimeZone() {
        // 1 January 03:00 UTC is still New Year's Eve in New York.
        let newYear = Date.iso("2026-01-01T03:00:00Z")

        #expect(WatchHistory.date(newYear, isIn: 2025, calendar: calendar))
        #expect(!WatchHistory.date(newYear, isIn: 2026, calendar: calendar))
        #expect(WatchHistory.date(newYear, isIn: nil, calendar: calendar), "No year means no filter")
    }
}
