import Foundation
import Testing

@testable import TrackerKit

@Suite("Release formatter")
struct ReleaseFormatterTests {
    // Sunday 1 November 2026, 10:00 in New York.
    private let now = Date.iso("2026-11-01T15:00:00Z")
    private let calendar = Calendar.gregorian(timeZone: "America/New_York")
    private var formatter: ReleaseFormatter {
        ReleaseFormatter(calendar: calendar, locale: Locale(identifier: "en_US"), now: now)
    }

    @Test func sectionTitles() {
        let thursday = Date.iso("2026-11-05T05:00:00Z")

        #expect(formatter.title(for: .today) == "Today")
        #expect(formatter.title(for: .tomorrow) == "Tomorrow")
        #expect(formatter.title(for: .thisWeek(thursday)) == "Thursday")
        #expect(formatter.title(for: .later) == "Later")
        #expect(formatter.title(for: .unscheduled) == "No Upcoming Episodes")
    }

    @Test func shortReleaseShowsTimeThisWeekAndDateLater() {
        let tonight = Episode.sample(airstamp: .iso("2026-11-02T02:00:00Z"))
        let dateOnly = Episode.sample(airstamp: .iso("2026-11-03T12:00:00Z"), airdate: "2026-11-03", hasAirtime: false)
        let later = Episode.sample(airstamp: .iso("2026-11-20T02:00:00Z"), airdate: "2026-11-19")
        let aired = Episode.sample(airstamp: .iso("2026-10-20T02:00:00Z"))

        #expect(formatter.shortRelease(for: tonight)?.replacing("\u{202F}", with: " ") == "9:00 PM")
        #expect(formatter.shortRelease(for: dateOnly) == nil)
        #expect(formatter.shortRelease(for: later) == "Nov 19")
        #expect(formatter.shortRelease(for: aired) == nil)
    }

    @Test func fullRelease() {
        let timed = Episode.sample(airstamp: .iso("2026-11-06T02:00:00Z"))
        let dateOnly = Episode.sample(airstamp: .iso("2027-01-08T12:00:00Z"), airdate: "2027-01-08", hasAirtime: false)

        #expect(formatter.fullRelease(for: timed).replacing("\u{202F}", with: " ") == "Thursday, November 5 at 9:00 PM")
        #expect(formatter.fullRelease(for: dateOnly) == "Friday, January 8, 2027")
    }

    @Test func relativeRelease() {
        #expect(formatter.relativeRelease(for: .sample(airstamp: .iso("2026-11-02T02:00:00Z"))) == "Today")
        #expect(formatter.relativeRelease(for: .sample(airstamp: .iso("2026-11-02T20:00:00Z"))) == "Tomorrow")
        #expect(formatter.relativeRelease(for: .sample(airstamp: .iso("2026-11-06T02:00:00Z"))) == "in 4 days")
        #expect(formatter.relativeRelease(for: .sample(airstamp: .iso("2026-10-31T20:00:00Z"))) == "Yesterday")
        #expect(formatter.relativeRelease(for: .sample(airstamp: .iso("2026-10-25T20:00:00Z"))) == "7 days ago")
    }

    @Test func slotDescriptions() {
        let pacific = ReleaseFormatter(
            calendar: .gregorian(timeZone: "America/Los_Angeles"),
            locale: Locale(identifier: "en_US"),
            now: now
        )

        let weekly = AiringSlot(weekdays: [5], time: "21:00", timeZoneIdentifier: "America/New_York")
        let weeknights = AiringSlot(weekdays: [2, 3, 4, 5, 6], time: "07:00", timeZoneIdentifier: "America/New_York")
        let twiceWeekly = AiringSlot(weekdays: [2, 4], time: nil, timeZoneIdentifier: nil)
        let streaming = AiringSlot(weekdays: [6], time: nil, timeZoneIdentifier: nil)

        #expect(pacific.description(of: weekly)?.replacing("\u{202F}", with: " ") == "Thursdays at 6:00 PM")
        #expect(pacific.description(of: weeknights)?.replacing("\u{202F}", with: " ") == "Mon – Fri at 4:00 AM")
        #expect(pacific.description(of: twiceWeekly) == "Mon and Wed")
        #expect(pacific.description(of: streaming) == "Fridays")
        #expect(pacific.description(of: AiringSlot(weekdays: [], time: nil, timeZoneIdentifier: nil)) == nil)
    }

    @Test func periodTitles() {
        let thursday = Date.iso("2026-11-05T17:00:00Z")
        let nextYear = Date.iso("2027-01-05T17:00:00Z")
        let normalize = { (text: String) in text.replacing("\u{2009}", with: " ") }

        #expect(formatter.title(forPeriodContaining: thursday, scope: .month) == "November 2026")
        #expect(normalize(formatter.title(forPeriodContaining: thursday, scope: .week)) == "Nov 1 – 7")
        #expect(normalize(formatter.title(forPeriodContaining: nextYear, scope: .week)) == "Jan 3 – 9, 2027")
        #expect(formatter.title(forPeriodContaining: thursday, scope: .day) == "Thursday, November 5")
        #expect(formatter.title(forPeriodContaining: nextYear, scope: .day) == "Tuesday, January 5, 2027")
    }

    @Test func timeOfDay() {
        let timed = Episode.sample(airstamp: .iso("2026-11-06T02:00:00Z"))
        let dateOnly = Episode.sample(airstamp: .iso("2026-11-06T12:00:00Z"), hasAirtime: false)

        #expect(formatter.timeOfDay(for: timed)?.replacing("\u{202F}", with: " ") == "9:00 PM")
        #expect(formatter.timeOfDay(for: dateOnly) == nil)
    }

    @Test func compactRelease() {
        let aired = Episode.sample(airstamp: .iso("2016-07-15T07:00:00Z"), airdate: "2016-07-15")
        let upcoming = Episode.sample(airstamp: .iso("2026-11-06T02:00:00Z"))
        let upcomingDateOnly = Episode.sample(
            airstamp: .iso("2026-11-06T12:00:00Z"), airdate: "2026-11-06", hasAirtime: false)

        #expect(formatter.compactRelease(for: aired) == "Jul 15, 2016")
        #expect(formatter.compactRelease(for: upcoming).replacing("\u{202F}", with: " ") == "Nov 5, 2026 at 9:00 PM")
        #expect(formatter.compactRelease(for: upcomingDateOnly) == "Nov 6, 2026")
    }
}
