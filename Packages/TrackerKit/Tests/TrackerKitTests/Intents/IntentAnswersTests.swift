import Foundation
import Testing

@testable import TrackerKit

@Suite("Siri answers")
struct IntentAnswersTests {
    // Sunday 1 November 2026, 10:00 in New York.
    private let now = Date.iso("2026-11-01T15:00:00Z")
    private var answers: IntentAnswers {
        IntentAnswers(calendar: .gregorian(timeZone: "America/New_York"), locale: Locale(identifier: "en_US"), now: now)
    }

    private struct Show {
        var name: String
        var platform: String?
        var episodes: [Episode] = []
        var plans: [WatchPlan] = []
        var watched: Set<Int> = []
    }

    private func items(_ shows: [Show]) -> [IntentAnswers.TonightItem] {
        answers.tonightItems(
            for: shows,
            releases: \.episodes,
            plans: \.plans,
            watchedIDs: \.watched,
            name: \.name,
            platform: \.platform
        )
    }

    private func normalized(_ text: String) -> String { text.replacing("\u{202F}", with: " ") }

    @Test func tonightListsReleasesThenPlansInTimeOrder() {
        let tonight = Episode.sample(id: 1, season: 2, number: 4, airstamp: .iso("2026-11-02T02:00:00Z"))  // 9 PM
        let old = Episode.sample(id: 2, season: 1, number: 3, airstamp: .iso("2025-01-01T02:00:00Z"))
        let shows = [
            Show(name: "Severance", platform: "Apple TV", episodes: [tonight]),
            Show(
                name: "Glass Orchard", platform: "BBC One", episodes: [old],
                plans: [WatchPlan(episode: old, date: .iso("2026-11-02T01:00:00Z"))]),
        ]

        let found = items(shows)

        #expect(found.map(\.showName) == ["Glass Orchard", "Severance"], "8 PM plan before the 9 PM release")
        #expect(
            normalized(answers.tonight(found))
                == "New today: Severance S2 E4 at 9:00 PM on Apple TV. You planned to watch Glass Orchard S1 E3 at 8:00 PM."
        )
    }

    @Test func watchedEpisodesAndOtherDaysAreLeftOut() {
        let today = Episode.sample(id: 1, airstamp: .iso("2026-11-02T02:00:00Z"))
        let tomorrow = Episode.sample(id: 2, airstamp: .iso("2026-11-03T02:00:00Z"))

        #expect(items([Show(name: "Show", episodes: [today, tomorrow], watched: [1])]).isEmpty)
        #expect(answers.tonight([]) == "Nothing new is on today, and you have nothing planned.")
    }

    @Test func dateOnlyReleasesHaveNoTime() {
        let drop = Episode.sample(
            id: 1, season: 3, number: 1, airstamp: .iso("2026-11-01T12:00:00Z"), airdate: "2026-11-01",
            hasAirtime: false)

        #expect(
            answers.tonight(items([Show(name: "The Quiet Hours", platform: "Netflix", episodes: [drop])]))
                == "New today: The Quiet Hours S3 E1 on Netflix.")
    }

    private func progress(_ watched: Set<Int>, including upcoming: Bool = true) -> WatchProgress {
        var episodes = [
            Episode.sample(id: 1, season: 1, number: 1, airstamp: now.addingTimeInterval(-7 * 86_400)),
            Episode.sample(id: 2, season: 1, number: 2, airstamp: now.addingTimeInterval(-86_400)),
        ]
        if upcoming { episodes.append(.sample(id: 3, season: 1, number: 3, airstamp: .iso("2026-11-06T02:00:00Z"))) }
        return WatchProgress(episodes: episodes, watchedIDs: watched, now: now)
    }

    @Test func nextEpisodeAnswers() {
        let named: (Episode) -> String? = { "Chapter \($0.number ?? 0)" }

        #expect(
            answers.nextEpisode(of: "Harbor City", progress: progress([1]), episodeName: named)
                == "Next up in Harbor City: S1 E2, Chapter 2.")
        #expect(
            answers.nextEpisode(of: "Harbor City", progress: progress([1]), episodeName: { _ in nil })
                == "Next up in Harbor City: S1 E2.")
        #expect(
            normalized(answers.nextEpisode(of: "Harbor City", progress: progress([1, 2]), episodeName: named))
                == "You're caught up on Harbor City. S1 E3 comes out Thursday, November 5 at 9:00 PM."
        )
        #expect(
            answers.nextEpisode(of: "Harbor City", progress: progress([1, 2], including: false), episodeName: named)
                == "You've watched every episode of Harbor City.")
        #expect(
            answers.nextEpisode(
                of: "Harbor City", progress: WatchProgress(episodes: [], watchedIDs: [], now: now), episodeName: named)
                == "There are no episodes of Harbor City to watch yet."
        )
    }

    @Test func markedWatchedAnswers() {
        let episode = Episode.sample(id: 1, season: 1, number: 2, airstamp: now)
        let next = Episode.sample(id: 2, season: 1, number: 3, airstamp: now)

        #expect(
            answers.markedWatched(episode, of: "Harbor City", nowNext: next)
                == "Marked Harbor City S1 E2 watched. Next up: S1 E3.")
        #expect(answers.markedWatched(episode, of: "Harbor City", nowNext: nil) == "Marked Harbor City S1 E2 watched.")
        #expect(
            answers.markedWatched(nil, of: "Harbor City", nowNext: nil) == "You're already caught up on Harbor City.")
    }
}
