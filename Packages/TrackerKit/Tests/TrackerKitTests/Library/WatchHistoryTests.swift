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

    @Test func yearsFollowTheLocalTimeZone() {
        // 1 January 03:00 UTC is still New Year's Eve in New York.
        let newYear = Date.iso("2026-01-01T03:00:00Z")

        #expect(WatchHistory.date(newYear, isIn: 2025, calendar: calendar))
        #expect(!WatchHistory.date(newYear, isIn: 2026, calendar: calendar))
        #expect(WatchHistory.date(newYear, isIn: nil, calendar: calendar), "No year means no filter")
    }
}
