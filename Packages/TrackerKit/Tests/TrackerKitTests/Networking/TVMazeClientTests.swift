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

    @Test func showRequestEmbedsEpisodes() async throws {
        let http = MockHTTPClient([.response(status: 200, data: try Fixture.data("show-kardashians"))])

        let show = try await makeClient(http).show(id: 59888)

        #expect(show.nextEpisode != nil)
        let url = try #require(http.requests.first?.url)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.path == "/shows/59888")
        #expect(
            components.queryItems == [
                URLQueryItem(name: "embed[]", value: "nextepisode"),
                URLQueryItem(name: "embed[]", value: "previousepisode"),
            ]
        )
    }

    @Test func retriesRateLimitedRequestsWithBackoff() async throws {
        let sleeps = SleepRecorder()
        let http = MockHTTPClient([
            .response(status: 429),
            .response(status: 429, headers: ["Retry-After": "5"]),
            .response(status: 200, data: try Fixture.data("show-severance")),
        ])

        let show = try await makeClient(http, sleeps: sleeps).show(id: 44933)

        #expect(show.name == "Severance")
        #expect(http.requests.count == 3)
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
