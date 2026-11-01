import Foundation
import Testing

@testable import TrackerKit

@Suite("Episode release day")
struct EpisodeReleaseDayTests {
    @Test func timedEpisodeUsesLocalTime() {
        // 9 PM Eastern on Thursday is 6 PM Pacific the same day, but 2 AM Friday in London.
        let episode = Episode.sample(airstamp: .iso("2026-11-06T02:00:00Z"), airdate: "2026-11-05")

        #expect(episode.releaseDay(in: .gregorian(timeZone: "America/Los_Angeles")) == .iso("2026-11-05T08:00:00Z"))
        #expect(episode.releaseDay(in: .gregorian(timeZone: "Europe/London")) == .iso("2026-11-06T00:00:00Z"))
    }

    @Test func dateOnlyEpisodeKeepsItsPublishedDate() {
        // TVmaze stamps date-only releases at noon UTC, which is the next day at UTC+14.
        let episode = Episode.sample(airstamp: .iso("2025-03-21T12:00:00Z"), airdate: "2025-03-21", hasAirtime: false)
        let kiribati = Calendar.gregorian(timeZone: "Pacific/Kiritimati")

        let day = episode.releaseDay(in: kiribati)

        #expect(
            kiribati.dateComponents([.year, .month, .day], from: day) == DateComponents(year: 2025, month: 3, day: 21))
    }

    @Test func dateOnlyEpisodeWithMalformedDateFallsBackToAirstamp() {
        let episode = Episode.sample(airstamp: .iso("2025-03-21T12:00:00Z"), airdate: "", hasAirtime: false)
        let utc = Calendar.gregorian(timeZone: "UTC")

        #expect(episode.releaseDay(in: utc) == .iso("2025-03-21T00:00:00Z"))
    }

    @Test(arguments: [
        (Int?.some(2), Int?.some(5), String?.some("S2 E5")),
        (3, nil, "S3"),
        (nil, 12, "E12"),
        (nil, nil, nil),
    ])
    func code(season: Int?, number: Int?, expected: String?) {
        let episode = Episode.sample(season: season, number: number, airstamp: .now)
        #expect(episode.code == expected)
    }
}

@Suite("Release schedule")
struct ReleaseScheduleTests {
    // Sunday 1 November 2026, 10:00 in New York.
    private let now = Date.iso("2026-11-01T15:00:00Z")
    private let calendar = Calendar.gregorian(timeZone: "America/New_York")
    private var schedule: ReleaseSchedule { ReleaseSchedule(calendar: calendar, now: now) }

    private func episode(daysFromNow days: Int, hour: Int = 21) -> Episode {
        let day = calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: now))!
        return .sample(id: days, airstamp: calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)!)
    }

    @Test func windows() {
        let thursday = calendar.date(byAdding: .day, value: 4, to: calendar.startOfDay(for: now))!

        #expect(schedule.window(for: nil) == .unscheduled)
        #expect(schedule.window(for: episode(daysFromNow: 0, hour: 8)) == .today)
        #expect(schedule.window(for: episode(daysFromNow: 0)) == .today)
        #expect(schedule.window(for: episode(daysFromNow: 1)) == .tomorrow)
        #expect(schedule.window(for: episode(daysFromNow: 4)) == .thisWeek(thursday))
        #expect(schedule.window(for: episode(daysFromNow: 6)) != .later)
        #expect(schedule.window(for: episode(daysFromNow: 7)) == .later)
        #expect(schedule.window(for: episode(daysFromNow: -1)) == .unscheduled)
    }

    @Test func daylightSavingTransitionDoesNotSkipADay() {
        // US clocks fall back on 1 November 2026, so that day is 25 hours long.
        let justAfterMidnight = Date.iso("2026-11-01T04:30:00Z")
        let schedule = ReleaseSchedule(calendar: calendar, now: justAfterMidnight)
        let mondayNight = Episode.sample(airstamp: .iso("2026-11-03T02:00:00Z"))

        #expect(schedule.window(for: mondayNight) == .tomorrow)
    }

    @Test func sectionsAreOrderedBySoonestRelease() {
        struct Item: Equatable {
            var name: String
            var episode: Episode?
        }
        let items = [
            Item(name: "Unscheduled B", episode: nil),
            Item(name: "Later", episode: episode(daysFromNow: 20)),
            Item(name: "Tonight Late", episode: episode(daysFromNow: 0, hour: 22)),
            Item(name: "Thursday", episode: episode(daysFromNow: 4)),
            Item(name: "Tonight Early", episode: episode(daysFromNow: 0, hour: 19)),
            Item(name: "Unscheduled A", episode: nil),
            Item(name: "Tuesday", episode: episode(daysFromNow: 2)),
            Item(name: "Tomorrow", episode: episode(daysFromNow: 1)),
        ]

        let sections = schedule.sections(for: items, nextEpisode: \.episode, name: \.name)

        #expect(
            sections.map { $0.items.map(\.name) } == [
                ["Tonight Early", "Tonight Late"],
                ["Tomorrow"],
                ["Tuesday"],
                ["Thursday"],
                ["Later"],
                ["Unscheduled A", "Unscheduled B"],
            ])
        #expect(sections.first?.window == .today)
        #expect(sections.last?.window == .unscheduled)
    }

    @Test func emptyInputHasNoSections() {
        let sections = schedule.sections(for: [Episode?](), nextEpisode: { $0 }, name: { _ in "" })
        #expect(sections.isEmpty)
    }
}

@Suite("Airing slot")
struct AiringSlotTests {
    private let reference = Date.iso("2026-11-01T15:00:00Z")

    @Test func convertsToViewerTimeZone() {
        let slot = AiringSlot(weekdays: [5], time: "21:00", timeZoneIdentifier: "America/New_York")

        let local = slot.localized(to: .gregorian(timeZone: "America/Los_Angeles"), referenceDate: reference)

        #expect(local.weekdays == [5])
        #expect(local.time == DateComponents(hour: 18, minute: 0))
    }

    @Test func conversionCanMoveToTheNextWeekday() {
        let slot = AiringSlot(weekdays: [1, 4], time: "23:30", timeZoneIdentifier: "America/New_York")

        let local = slot.localized(to: .gregorian(timeZone: "Europe/London"), referenceDate: reference)

        #expect(local.weekdays == [2, 5])
        #expect(local.time == DateComponents(hour: 4, minute: 30))
    }

    @Test func slotWithoutTimeKeepsWeekdays() {
        let slot = AiringSlot(weekdays: [6], time: nil, timeZoneIdentifier: nil)

        let local = slot.localized(to: .gregorian(timeZone: "Europe/London"), referenceDate: reference)

        #expect(local.weekdays == [6])
        #expect(local.time == nil)
    }

    @Test(arguments: ["", "9pm", "25:00", "12:60", "12"])
    func invalidTimesAreIgnored(time: String) {
        #expect(AiringSlot.parse(time: time) == nil)
    }
}
