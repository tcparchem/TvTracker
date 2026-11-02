import Foundation
import Testing

@testable import TrackerKit

@Suite("TMDB client")
struct TMDBClientTests {
    private func client(_ http: MockHTTPClient, sleep: SleepRecorder = SleepRecorder()) -> TMDBClient {
        TMDBClient(accessToken: "test-token", httpClient: http, sleep: sleep.sleep)
    }

    @Test func findsTheShowThenReadsItsProviders() async throws {
        let http = MockHTTPClient([
            .response(status: 200, data: try Fixture.data("tmdb-find-severance")),
            .response(status: 200, data: try Fixture.data("tmdb-severance-watch-providers")),
        ])

        let availability = try #require(try await client(http).availability(imdbID: "tt11280740", region: "US"))

        let urls = http.requests.map { $0.url?.absoluteString }
        #expect(
            urls == [
                "https://api.themoviedb.org/3/find/tt11280740?external_source=imdb_id",
                "https://api.themoviedb.org/3/tv/95396/watch/providers",
            ])
        #expect(http.requests.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer test-token" })
        #expect(availability.region == "US")
        #expect(availability.link?.absoluteString == "https://www.themoviedb.org/tv/95396-severance/watch?locale=US")
        #expect(availability.stream.map(\.name) == ["Apple TV+", "Apple TV+ Amazon Channel"], "Display order")
        #expect(
            availability.stream.first?.logoURL?.absoluteString
                == "https://image.tmdb.org/t/p/w92/2E03IAZsX4ZaUqM7tXlctEPMGWS.jpg")
        #expect(availability.free.map(\.name) == ["Tubi TV", "Pluto TV"], "Free and ads, each one time")
        #expect(availability.free.last?.logoURL == nil)
        #expect(availability.purchase.map(\.name) == ["Apple TV Store", "Amazon Video"])
    }

    @Test func unknownShowsAreNotListed() async throws {
        let http = MockHTTPClient([.response(status: 200, data: Data(#"{"tv_results":[]}"#.utf8))])

        #expect(try await client(http).availability(imdbID: "tt0000001", region: "US") == nil)
        #expect(http.requests.count == 1)
    }

    @Test func otherRegionsHaveNoOptions() async throws {
        let http = MockHTTPClient([
            .response(status: 200, data: try Fixture.data("tmdb-find-severance")),
            .response(status: 200, data: try Fixture.data("tmdb-severance-watch-providers")),
        ])

        let availability = try await client(http).availability(imdbID: "tt11280740", region: "NZ")

        #expect(availability == WatchAvailability(region: "NZ"))
        #expect(availability?.isEmpty == true)
    }

    @Test func rejectedTokensAreServerErrors() async throws {
        let http = MockHTTPClient([.response(status: 401)])

        await #expect(throws: CatalogError.server(statusCode: 401)) {
            try await client(http).availability(imdbID: "tt11280740", region: "US")
        }
    }

    @Test func rateLimitedRequestsAreRetried() async throws {
        let sleep = SleepRecorder()
        let http = MockHTTPClient([
            .response(status: 429, headers: ["Retry-After": "2"]),
            .response(status: 200, data: Data(#"{"tv_results":[]}"#.utf8)),
        ])

        #expect(try await client(http, sleep: sleep).availability(imdbID: "tt11280740", region: "US") == nil)
        #expect(sleep.recorded == [.seconds(2)])
    }

    @Test(
        arguments: [
            ("abc.def", "abc.def"),
            (" abc ", "abc"),
            ("", nil),
            ("$(TMDB_READ_ACCESS_TOKEN)", nil),
        ] as [(String, String?)])
    func accessTokenFromBuildSetting(value: String, expected: String?) {
        #expect(TMDBClient.accessToken(fromBuildSetting: value) == expected)
    }

    @Test func missingBuildSettingHasNoToken() {
        #expect(TMDBClient.accessToken(fromBuildSetting: nil) == nil)
    }
}
