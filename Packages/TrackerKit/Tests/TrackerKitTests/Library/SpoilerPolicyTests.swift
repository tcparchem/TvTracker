import Foundation
import Testing

@testable import TrackerKit

@Suite("Spoiler policy")
struct SpoilerPolicyTests {
    private let now = Date.iso("2026-11-01T12:00:00Z")
    private var episodes: [Episode] {
        (1...4).map {
            .sample(id: $0, season: 1, number: $0, airstamp: now.addingTimeInterval(Double($0 - 4) * 86_400))
        }
    }

    private func progress(_ watched: Set<Int>) -> WatchProgress {
        WatchProgress(episodes: episodes, watchedIDs: watched, now: now)
    }

    @Test func watchedAndNextEpisodesStayVisible() {
        let progress = progress([1])

        #expect(!SpoilerPolicy.hidesDetails(of: 1, in: progress, isEnabled: true), "Watched")
        #expect(!SpoilerPolicy.hidesDetails(of: 2, in: progress, isEnabled: true), "Next up")
        #expect(SpoilerPolicy.hidesDetails(of: 3, in: progress, isEnabled: true))
        #expect(SpoilerPolicy.hiddenEpisodeIDs(in: progress, isEnabled: true) == [3, 4])
    }

    @Test func aShowNotStartedShowsOnlyTheFirstEpisode() {
        #expect(SpoilerPolicy.hiddenEpisodeIDs(in: progress([]), isEnabled: true) == [2, 3, 4])
    }

    @Test func turningItOffShowsEverything() {
        #expect(SpoilerPolicy.hiddenEpisodeIDs(in: progress([]), isEnabled: false).isEmpty)
        #expect(!SpoilerPolicy.hidesDetails(of: 4, in: progress([]), isEnabled: false))
    }

    @Test func unknownEpisodesAreHiddenUnlessWatched() {
        #expect(SpoilerPolicy.hidesDetails(of: 99, in: progress([1]), isEnabled: true))
        #expect(!SpoilerPolicy.hidesDetails(of: 99, in: progress([99]), isEnabled: true))
    }

    @Test func displayPreferencesDefaultToHiding() throws {
        #expect(DisplayPreferences().hidesSpoilers)
        let decoded = try JSONDecoder().decode(DisplayPreferences.self, from: Data("{}".utf8))
        #expect(decoded.hidesSpoilers)
    }
}
