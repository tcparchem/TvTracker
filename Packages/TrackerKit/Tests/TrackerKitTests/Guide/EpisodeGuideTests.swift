import Foundation
import Testing

@testable import TrackerKit

@MainActor
@Suite("Episode guide")
struct EpisodeGuideTests {
    private let catalog = StubCatalog()
    private let seasons = [
        SeasonSummary(id: 10, number: 1),
        SeasonSummary(id: 20, number: 2),
        SeasonSummary(id: 30, number: 3),
        SeasonSummary(id: 99, number: nil, name: "Specials"),
    ]

    @Test func startsOnThePreferredSeasonOrTheLatest() {
        #expect(EpisodeGuide(catalog: catalog, seasons: seasons, preferredSeason: 2).selectedSeason?.number == 2)
        #expect(EpisodeGuide(catalog: catalog, seasons: seasons, preferredSeason: 7).selectedSeasonID == 30)
        #expect(EpisodeGuide(catalog: catalog, seasons: seasons).selectedSeasonID == 30, "Specials aren't the latest")
        #expect(EpisodeGuide(catalog: catalog, seasons: []).selectedSeasonID == nil)
    }

    @Test func loadsEpisodesInOrderAndCachesThem() async {
        catalog.setSeasonEpisodes(
            .success([.sample(id: 3, number: 2), .sample(id: 9, number: nil), .sample(id: 1, number: 1)]),
            for: 30
        )
        let guide = EpisodeGuide(catalog: catalog, seasons: seasons)

        await guide.loadSelectedSeason()
        await guide.loadSelectedSeason()

        guard case .loaded(let episodes) = guide.selectedState else {
            Issue.record("Expected loaded episodes, got \(String(describing: guide.selectedState))")
            return
        }
        #expect(episodes.map(\.id) == [1, 3, 9], "Numbered episodes first, specials last")
        #expect(catalog.requestedSeasonIDs == [30])
    }

    @Test func switchingSeasonsLoadsEachOnce() async {
        catalog.setSeasonEpisodes(.success([.sample(id: 1, number: 1)]), for: 10)
        catalog.setSeasonEpisodes(.success([.sample(id: 2, number: 1)]), for: 30)
        let guide = EpisodeGuide(catalog: catalog, seasons: seasons)

        await guide.loadSelectedSeason()
        guide.selectedSeasonID = 10
        await guide.loadSelectedSeason()
        guide.selectedSeasonID = 30
        await guide.loadSelectedSeason()

        #expect(catalog.requestedSeasonIDs == [30, 10])
    }

    @Test func failuresCanBeRetried() async {
        catalog.setSeasonEpisodes(.failure(.offline), for: 30)
        let guide = EpisodeGuide(catalog: catalog, seasons: seasons)

        await guide.loadSelectedSeason()
        #expect(guide.selectedState == .failed(.offline))

        catalog.setSeasonEpisodes(.success([.sample(id: 1, number: 1)]), for: 30)
        await guide.loadSelectedSeason()
        #expect(guide.selectedState == .loaded([.sample(id: 1, number: 1)]))
    }

    @Test func cancelledLoadsAreForgotten() async {
        catalog.setSeasonEpisodes(.failure(.cancelled), for: 30)
        let guide = EpisodeGuide(catalog: catalog, seasons: seasons)

        await guide.loadSelectedSeason()

        #expect(guide.selectedState == nil)
    }
}
