import Foundation
import Synchronization
import Testing

@testable import TrackerKit

enum Fixture {
    static func data(_ name: String) throws -> Data {
        let url = try #require(
            Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
            "Missing fixture \(name).json"
        )
        return try Data(contentsOf: url)
    }
}

/// Returns canned responses in order and records every request it receives.
final class MockHTTPClient: HTTPClient {
    enum Reply {
        case response(status: Int, data: Data = Data(), headers: [String: String] = [:])
        case failure(any Error)
    }

    private let state: Mutex<(replies: [Reply], requests: [URLRequest])>

    init(_ replies: [Reply]) {
        state = Mutex((replies, []))
    }

    var requests: [URLRequest] { state.withLock { $0.requests } }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let reply = state.withLock { state in
            state.requests.append(request)
            return state.replies.isEmpty ? nil : state.replies.removeFirst()
        }
        switch reply {
        case .response(let status, let data, let headers):
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: status,
                httpVersion: "HTTP/1.1",
                headerFields: headers
            )!
            return (data, response)
        case .failure(let error):
            throw error
        case nil:
            throw URLError(.resourceUnavailable)
        }
    }
}

/// Records requested sleeps instead of waiting.
final class SleepRecorder: Sendable {
    private let durations = Mutex<[Duration]>([])

    var recorded: [Duration] { durations.withLock { $0 } }

    var sleep: @Sendable (Duration) async throws -> Void {
        { [self] duration in record(duration) }
    }

    private func record(_ duration: Duration) {
        durations.withLock { $0.append(duration) }
    }
}

/// A catalog whose responses tests control per show, and which tracks request concurrency.
final class StubCatalog: ShowCatalog {
    private struct State {
        var shows: [Int: Result<ShowDetails, CatalogError>] = [:]
        var seasonEpisodes: [Int: Result<[GuideEpisode], CatalogError>] = [:]
        var requestedSeasonIDs: [Int] = []
        var requestedIDs: [Int] = []
        var inFlight = 0
        var maxInFlight = 0
    }

    private let state = Mutex(State())
    private let delay: Duration

    init(delay: Duration = .zero) {
        self.delay = delay
    }

    func setShow(_ details: ShowDetails) {
        state.withLock { $0.shows[details.id] = .success(details) }
    }

    func setFailure(_ error: CatalogError, for id: Int) {
        state.withLock { $0.shows[id] = .failure(error) }
    }

    func setSeasonEpisodes(_ result: Result<[GuideEpisode], CatalogError>, for seasonID: Int) {
        state.withLock { $0.seasonEpisodes[seasonID] = result }
    }

    var requestedIDs: [Int] { state.withLock { $0.requestedIDs } }
    var requestedSeasonIDs: [Int] { state.withLock { $0.requestedSeasonIDs } }
    var maxInFlight: Int { state.withLock { $0.maxInFlight } }

    func searchShows(matching query: String) async throws(CatalogError) -> [ShowDetails] {
        state.withLock { state in
            state.shows.values.compactMap { try? $0.get() }.filter { $0.name.localizedStandardContains(query) }
        }
    }

    func episodes(inSeason seasonID: Int) async throws(CatalogError) -> [GuideEpisode] {
        let result = state.withLock { state in
            state.requestedSeasonIDs.append(seasonID)
            return state.seasonEpisodes[seasonID] ?? .failure(.notFound)
        }
        return try result.get()
    }

    func show(id: Int) async throws(CatalogError) -> ShowDetails {
        state.withLock { state in
            state.requestedIDs.append(id)
            state.inFlight += 1
            state.maxInFlight = max(state.maxInFlight, state.inFlight)
        }
        if delay > .zero { try? await Task.sleep(for: delay) }
        let result = state.withLock { state in
            state.inFlight -= 1
            return state.shows[id] ?? .failure(.notFound)
        }
        return try result.get()
    }
}

extension ShowDetails {
    static func sample(
        id: Int = 1,
        name: String = "Sample Show",
        platform: Platform? = Platform(name: "Netflix", kind: .streaming),
        nextEpisode: Episode? = nil,
        previousEpisode: Episode? = nil,
        episodes: [Episode] = [],
        runStatus: RunStatus = .running,
        seasons: [SeasonSummary] = [],
        imdbID: String? = nil
    ) -> ShowDetails {
        ShowDetails(
            id: id,
            name: name,
            platform: platform,
            runStatus: runStatus,
            premieredYear: 2024,
            genres: ["Drama"],
            summary: "A summary.",
            posterURL: URL(string: "https://example.com/poster.jpg"),
            thumbnailURL: URL(string: "https://example.com/poster-small.jpg"),
            webURL: URL(string: "https://example.com/show"),
            airingSlot: AiringSlot(weekdays: [5], time: "21:00", timeZoneIdentifier: "America/New_York"),
            nextEpisode: nextEpisode,
            previousEpisode: previousEpisode,
            episodes: episodes,
            seasons: seasons,
            imdbID: imdbID
        )
    }
}

extension Episode {
    static func sample(
        id: Int = 1,
        season: Int? = 1,
        number: Int? = 1,
        airstamp: Date,
        airdate: String = "2026-01-01",
        hasAirtime: Bool = true
    ) -> Episode {
        Episode(
            id: id,
            name: "Episode \(id)",
            season: season,
            number: number,
            airstamp: airstamp,
            airdate: airdate,
            hasAirtime: hasAirtime,
            runtimeMinutes: 45
        )
    }
}

extension Calendar {
    static func gregorian(timeZone identifier: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }
}

extension Date {
    /// Parses an ISO 8601 timestamp, for readable test data.
    static func iso(_ value: String) -> Date {
        try! Date(value, strategy: .iso8601)
    }
}

extension GuideEpisode {
    static func sample(id: Int, season: Int = 1, number: Int?, airdate: String = "2026-01-01") -> GuideEpisode {
        GuideEpisode(
            id: id,
            name: "Episode \(id)",
            season: season,
            number: number,
            airstamp: nil,
            airdate: airdate,
            hasAirtime: false,
            runtimeMinutes: nil,
            summary: nil,
            imageURL: nil
        )
    }
}
