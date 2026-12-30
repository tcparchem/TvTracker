import Foundation
import Testing

@testable import TrackerKit

struct WatchPlanSuggestionTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }

    /// Noon on December 30, 2026, in New York.
    private let today = Date.iso("2026-12-30T17:00:00Z")

    private func episode(_ airstamp: String, airdate: String, hasAirtime: Bool = true) -> Episode {
        Episode(
            id: 1, name: "Pilot", season: 1, number: 1, airstamp: .iso(airstamp), airdate: airdate,
            hasAirtime: hasAirtime, runtimeMinutes: 50)
    }

    private func suggestion(_ episode: Episode?, on day: Date? = nil) -> Date {
        WatchPlan.suggestedDate(for: episode, on: day ?? today, calendar: calendar)
    }

    @Test func releasedEpisodeIsSuggestedForTheEvening() {
        let released = episode("2026-12-01T02:00:00Z", airdate: "2026-11-30")

        #expect(suggestion(released) == .iso("2026-12-31T01:00:00Z"))
        #expect(suggestion(nil) == .iso("2026-12-31T01:00:00Z"))
    }

    @Test func upcomingEpisodeIsSuggestedForItsReleaseDay() {
        // Out at 3 AM on January 1.
        let upcoming = episode("2027-01-01T08:00:00Z", airdate: "2027-01-01")

        #expect(suggestion(upcoming) == .iso("2027-01-02T01:00:00Z"))
    }

    @Test func dateOnlyReleaseKeepsItsPublishedDay() {
        let upcoming = episode("2027-01-01T00:00:00Z", airdate: "2027-01-01", hasAirtime: false)

        #expect(suggestion(upcoming) == .iso("2027-01-02T01:00:00Z"))
    }

    @Test func lateAiringIsSuggestedForItsAirTime() {
        // 10 PM on January 1.
        let late = episode("2027-01-02T03:00:00Z", airdate: "2027-01-01")

        #expect(suggestion(late) == .iso("2027-01-02T03:00:00Z"))
    }

    @Test func aLaterSelectedDayIsKept() {
        let upcoming = episode("2027-01-01T08:00:00Z", airdate: "2027-01-01")

        #expect(suggestion(upcoming, on: .iso("2027-01-05T17:00:00Z")) == .iso("2027-01-06T01:00:00Z"))
    }
}
