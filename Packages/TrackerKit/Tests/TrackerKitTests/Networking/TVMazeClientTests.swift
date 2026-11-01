import Foundation
import Testing

@testable import TrackerKit

@Suite("TVmaze client")
struct TVMazeClientTests {
    private func makeClient(_ http: MockHTTPClient, sleeps: SleepRecorder = SleepRecorder()) -> TVMazeClient {
        TVMazeClient(httpClient: http, maxAttempts: 3, sleep: sleeps.sleep)
    }

    @Test func searchSendsTrimmedQuery() async throws {
        let http = MockHTTPClient([.response(status: 200, data: try Fixture.data("search-the-last-of-us"))])

        let shows = try await makeClient(http).searchShows(matching: "  the last of us ")

        #expect(shows.count == 2)
        let url = try #require(http.requests.first?.url)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.host == "api.tvmaze.com")
        #expect(components.path == "/search/shows")
        #expect(components.queryItems == [URLQueryItem(name: "q", value: "the last of us")])
    }

    @Test func blankSearchDoesNotHitTheNetwork() async throws {
        let http = MockHTTPClient([])

        let shows = try await makeClient(http).searchShows(matching: "   ")

        #expect(shows.isEmpty)
        #expect(http.requests.isEmpty)
    }

    @Test func showRequestEmbedsEpisodesAndSeasons() async throws {
        let http = MockHTTPClient([
            .response(status: 200, data: try Fixture.data("show-kardashians")),
            .response(status: 200, data: Data("[]".utf8)),
        ])

        let show = try await makeClient(http).show(id: 59888)

        #expect(show.nextEpisode != nil)
        #expect(http.requests.count == 2, "The show, then its episode list")
        let url = try #require(http.requests.first?.url)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.path == "/shows/59888")
        #expect(
            components.queryItems == [
                URLQueryItem(name: "embed[]", value: "nextepisode"),
                URLQueryItem(name: "embed[]", value: "previousepisode"),
                URLQueryItem(name: "embed[]", value: "seasons"),
            ]
        )
    }

    @Test func showLoadsEveryEpisode() async throws {
        let http = MockHTTPClient([
            .response(status: 200, data: try Fixture.data("show-kardashians-seasons")),
            .response(status: 200, data: try Fixture.data("show-59888-episodes")),
        ])

        let show = try await makeClient(http).show(id: 59888)

        #expect(http.requests.count == 2)
        let episodesURL = try #require(http.requests.last?.url)
        #expect(episodesURL.path() == "/shows/59888/episodes")
        #expect(episodesURL.query() == nil)
        #expect(show.episodes.count == 80)
        #expect(Set(show.episodes.compactMap(\.season)) == Set(1...8))
        #expect(show.episodes.contains(try #require(show.nextEpisode)))
        #expect(show.episodes == show.episodes.sorted { $0.airstamp < $1.airstamp })
    }

    @Test func veryLongShowsLoadOnlyTheirCurrentSeasons() async throws {
        // Thirty yearly seasons with no announced episode counts, as daily shows have.
        let seasons = (1...30).map { #"{"id": \#($0), "number": \#($0), "premiereDate": "\#(1996 + $0)-01-01"}"# }
        let show = #"""
            {"id": 1, "name": "Daily", "_embedded": {
              "previousepisode": {"id": 9, "season": 30, "number": 2, "airstamp": "2026-10-30T12:00:00+00:00"},
              "seasons": [\#(seasons.joined(separator: ","))]}}
            """#
        let http = MockHTTPClient([
            .response(status: 200, data: Data(show.utf8)),
            .response(status: 200, data: Data("[]".utf8)),
        ])
        let client = TVMazeClient(httpClient: http, now: { .iso("2026-11-01T12:00:00Z") })

        _ = try await client.show(id: 1)

        #expect(http.requests.last?.url?.path() == "/seasons/30/episodes")
    }

    @Test func episodeCountEstimateAssumesAFullSeasonWhenUnknown() {
        let seasons = [SeasonSummary(id: 1, number: 1, episodeCount: 8), SeasonSummary(id: 2, number: 2)]

        #expect(TVMazeClient.estimatedEpisodeCount(of: seasons) == 8 + TVMazeClient.assumedEpisodesPerSeason)
    }

    @Test func failedEpisodeRequestFailsTheShow() async throws {
        let http = MockHTTPClient([
            .response(status: 200, data: try Fixture.data("show-kardashians-seasons")),
            .response(status: 500),
        ])

        await #expect(throws: CatalogError.server(statusCode: 500)) {
            try await makeClient(http).show(id: 59888)
        }
    }

    @Test func relevantSeasonsAreActiveOrUpcoming() throws {
        func season(_ id: Int, _ number: Int, premiere: String?) -> TVMazeSeason {
            TVMazeSeason(id: id, number: number, premiereDate: premiere)
        }
        func episode(season: Int) -> TVMazeEpisode {
            TVMazeEpisode(id: season, season: season, airstamp: "2026-01-01T00:00:00+00:00")
        }
        var show = TVMazeShow(id: 1, name: "Show")
        show.embedded = TVMazeShow.Embedded(
            nextepisode: nil,
            previousepisode: episode(season: 3),
            seasons: [
                season(10, 1, premiere: "2020-01-01"),
                season(20, 2, premiere: "2022-01-01"),
                season(30, 3, premiere: "2025-01-01"),
                season(40, 4, premiere: "2027-01-01"),
                season(50, 5, premiere: nil),
            ]
        )

        let ids = TVMazeClient.relevantSeasonIDs(of: show, now: .iso("2026-11-01T12:00:00Z"))

        #expect(ids == [30, 40])
    }

    @Test func mergedEpisodesAreUniqueAndOrdered() {
        let early = Episode.sample(id: 1, airstamp: .iso("2026-01-01T00:00:00Z"))
        let late = Episode.sample(id: 2, airstamp: .iso("2026-02-01T00:00:00Z"))

        #expect(TVMazeClient.merged([late, early, late]) == [early, late])
    }

    @Test func seasonEpisodesForTheGuide() async throws {
        let http = MockHTTPClient([.response(status: 200, data: try Fixture.data("season-9601-episodes"))])

        let episodes = try await makeClient(http).episodes(inSeason: 9601)

        #expect(episodes.count == 8)
        #expect(http.requests.first?.url?.path() == "/seasons/9601/episodes")
    }

    @Test func retriesRateLimitedRequestsWithBackoff() async throws {
        let sleeps = SleepRecorder()
        let http = MockHTTPClient([
            .response(status: 429),
            .response(status: 429, headers: ["Retry-After": "5"]),
            .response(status: 200, data: try Fixture.data("show-severance")),
            .response(status: 200, data: Data("[]".utf8)),
        ])

        let show = try await makeClient(http, sleeps: sleeps).show(id: 44933)

        #expect(show.name == "Severance")
        #expect(http.requests.count == 4, "Three tries for the show, then its episode list")
        #expect(sleeps.recorded == [.seconds(1), .seconds(5)])
    }

    @Test func givesUpAfterMaxAttempts() async {
        let http = MockHTTPClient(Array(repeating: .response(status: 429), count: 3))

        await #expect(throws: CatalogError.rateLimited) {
            try await makeClient(http).show(id: 1)
        }
        #expect(http.requests.count == 3)
    }

    @Test(arguments: [
        (MockHTTPClient.Reply.response(status: 404), CatalogError.notFound),
        (.response(status: 503), .server(statusCode: 503)),
        (.response(status: 200, data: Data("not json".utf8)), .invalidResponse),
        (.failure(URLError(.notConnectedToInternet)), .offline),
        (.failure(URLError(.cancelled)), .cancelled),
        (.failure(CancellationError()), .cancelled),
    ])
    func mapsFailures(reply: MockHTTPClient.Reply, expected: CatalogError) async {
        let http = MockHTTPClient([reply])

        await #expect(throws: expected) {
            try await makeClient(http).show(id: 1)
        }
    }

    @Test func everyErrorHasAMessage() {
        let errors: [CatalogError] = [
            .offline, .rateLimited, .notFound, .server(statusCode: 500), .invalidResponse, .cancelled,
        ]
        for error in errors {
            #expect(error.errorDescription?.isEmpty == false)
        }
    }
}
