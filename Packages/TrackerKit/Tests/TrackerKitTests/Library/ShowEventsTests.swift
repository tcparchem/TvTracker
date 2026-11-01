import Foundation
import Testing

@testable import TrackerKit

@Suite("Season change detection")
struct SeasonChangeDetectorTests {
    private let today = "2026-11-01"

    private func season(_ number: Int, premiere: String? = nil) -> SeasonSummary {
        SeasonSummary(id: number * 10, number: number, premiereDate: premiere)
    }

    private func events(
        from old: [SeasonSummary],
        _ oldStatus: RunStatus = .running,
        to new: [SeasonSummary],
        _ newStatus: RunStatus = .running
    ) -> [ShowEvent.Kind] {
        SeasonChangeDetector.events(
            from: SeasonSnapshot(runStatus: oldStatus, seasons: old),
            to: .sample(runStatus: newStatus, seasons: new),
            today: today
        )
    }

    @Test func newSeasonWithoutADateIsARenewal() {
        #expect(
            events(from: [season(1), season(2)], to: [season(1), season(2), season(3)]) == [
                .newSeason(number: 3, premiereDate: nil)
            ])
    }

    @Test func newSeasonWithAFutureDate() {
        #expect(
            events(from: [season(1)], to: [season(1), season(2, premiere: "2027-03-05")])
                == [.newSeason(number: 2, premiereDate: "2027-03-05")]
        )
    }

    @Test func newSeasonThatAlreadyPremieredHasNoDate() {
        #expect(
            events(from: [season(1)], to: [season(1), season(2, premiere: "2026-10-01")])
                == [.newSeason(number: 2, premiereDate: nil)]
        )
    }

    @Test func premiereDateAnnouncedForAKnownSeason() {
        #expect(
            events(from: [season(1), season(2)], to: [season(1), season(2, premiere: "2027-01-10")])
                == [.premiereScheduled(season: 2, premiereDate: "2027-01-10")]
        )
        #expect(
            events(from: [season(2, premiere: "2027-01-10")], to: [season(2, premiere: "2027-02-01")]).isEmpty,
            "A moved date isn't news"
        )
    }

    @Test func returningFromHiatusIsARenewal() {
        #expect(events(from: [season(2)], .toBeDetermined, to: [season(2)], .running) == [.renewed])
        #expect(events(from: [season(2)], .ended, to: [season(2)], .running) == [.renewed])
        #expect(events(from: [season(2)], .running, to: [season(2)], .ended).isEmpty, "Cancellations aren't renewals")
    }

    @Test func nothingChangedOrNothingToCompare() {
        #expect(events(from: [season(1)], to: [season(1)]).isEmpty)
        #expect(events(from: [], to: [season(1), season(2)]).isEmpty, "First refresh only sets a baseline")
        #expect(events(from: [season(1)], to: []).isEmpty)
    }
}
