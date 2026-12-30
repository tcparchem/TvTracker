import Foundation
import Testing

@testable import TrackerKit

@Suite("Watch progress")
struct WatchProgressTests {
    private let now = Date.iso("2026-11-01T12:00:00Z")

    /// Season 1 (3 episodes) and season 2 (2 aired, 1 upcoming), given out of order on purpose.
    private var episodes: [Episode] {
        [
            .sample(id: 21, season: 2, number: 1, airstamp: .iso("2026-10-01T02:00:00Z")),
            .sample(id: 13, season: 1, number: 3, airstamp: .iso("2025-01-15T02:00:00Z")),
            .sample(id: 11, season: 1, number: 1, airstamp: .iso("2025-01-01T02:00:00Z")),
            .sample(id: 23, season: 2, number: 3, airstamp: .iso("2026-11-05T02:00:00Z")),
            .sample(id: 12, season: 1, number: 2, airstamp: .iso("2025-01-08T02:00:00Z")),
            .sample(id: 22, season: 2, number: 2, airstamp: .iso("2026-10-08T02:00:00Z")),
        ]
    }

    private func progress(_ watched: Set<Int>) -> WatchProgress {
        WatchProgress(episodes: episodes, watchedIDs: watched, now: now)
    }

    @Test func episodesAreInViewingOrder() {
        #expect(progress([]).episodes.map(\.id) == [11, 12, 13, 21, 22, 23])
        #expect(progress([]).airedEpisodes.map(\.id) == [11, 12, 13, 21, 22])
    }

    @Test func notStartedStartsWithTheFirstEpisode() {
        let progress = progress([])

        #expect(!progress.hasStarted)
        #expect(progress.nextUp?.id == 11)
        #expect(progress.remainingCount == 5)
        #expect(!progress.isCaughtUp)
        #expect(progress.watchedCount == 0)
    }

    @Test func nextUpFollowsTheLastWatchedEpisode() {
        // Skipping episode 12 doesn't hold the user back.
        let progress = progress([11, 13])

        #expect(progress.nextUp?.id == 21)
        #expect(progress.nextAiredUp?.id == 21)
        #expect(progress.remainingCount == 2)
        #expect(progress.watchedCount == 2)
    }

    @Test func caughtUpWhenOnlyUnreleasedEpisodesRemain() {
        let progress = progress([11, 12, 13, 21, 22])

        #expect(progress.isCaughtUp)
        #expect(progress.nextUp?.id == 23, "The upcoming episode is still next")
        #expect(progress.nextAiredUp == nil)
        #expect(progress.remainingCount == 0)
    }

    @Test func beforeAnyCheckMarkOnlyTheOngoingSeasonCountsAsBehind() {
        #expect(progress([]).behindCount == 2)
    }

    @Test func afterACheckMarkEveryReleasedEpisodeFromNextUpCountsAsBehind() {
        #expect(progress([11]).behindCount == 4)
        #expect(progress([21]).behindCount == 1)
        #expect(progress([11, 12, 13, 21, 22]).behindCount == 0)
    }

    @Test func aFullyReleasedSeasonIsNotOngoing() {
        let released = WatchProgress(episodes: episodes.filter { $0.id != 23 }, watchedIDs: [], now: now)

        #expect(released.behindCount == 0)
    }

    @Test func anAnnouncedSeasonIsNotOngoing() {
        let announced = WatchProgress(
            episodes: episodes.filter { $0.season == 1 }
                + [.sample(id: 21, season: 2, number: 1, airstamp: .iso("2026-12-01T02:00:00Z"))],
            watchedIDs: [],
            now: now
        )

        #expect(announced.behindCount == 0)
    }

    @Test func finishedShowHasNothingNext() {
        let finished = WatchProgress(
            episodes: episodes.filter { $0.id != 23 },
            watchedIDs: [11, 12, 13, 21, 22],
            now: now
        )

        #expect(finished.nextUp == nil)
        #expect(finished.isCaughtUp)
    }

    @Test func episodesThroughAnEpisodeCrossSeasons() {
        #expect(progress([]).episodeIDs(through: 21) == [11, 12, 13, 21])
        #expect(progress([]).episodeIDs(through: 999) == [999], "Unknown episodes stand alone")
    }
}
