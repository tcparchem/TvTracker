import Foundation

/// A `ShowCatalog` backed by the public TVmaze API, which needs no API key.
///
/// TVmaze allows roughly 20 calls every 10 seconds per IP. Rate-limited requests are retried with
/// exponential backoff, honouring `Retry-After` when the server sends it.
public struct TVMazeClient: ShowCatalog {
    public static let defaultBaseURL = URL(string: "https://api.tvmaze.com")!

    private let baseURL: URL
    private let httpClient: any HTTPClient
    private let maxAttempts: Int
    private let sleep: @Sendable (Duration) async throws -> Void
    private let now: @Sendable () -> Date

    public init(
        baseURL: URL = Self.defaultBaseURL,
        httpClient: any HTTPClient = URLSession.shared,
        maxAttempts: Int = 4,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.baseURL = baseURL
        self.httpClient = httpClient
        self.maxAttempts = max(1, maxAttempts)
        self.sleep = sleep
        self.now = now
    }

    public func searchShows(matching query: String) async throws(CatalogError) -> [ShowDetails] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let results: [TVMazeSearchResult] = try await get(
            "search/shows",
            query: [URLQueryItem(name: "q", value: trimmed)]
        )
        return results.map { ShowDetails($0.show) }
    }

    /// Shows estimated to have more episodes than this load only their current seasons, so that
    /// long-running daily shows don't download thousands of episodes on every refresh.
    static let fullEpisodeListLimit = 500
    /// The estimate for a season that hasn't announced its episode count.
    static let assumedEpisodesPerSeason = 25

    /// Fetches a show with its next and previous episodes, seasons, and every episode in order.
    ///
    /// Very long shows (see `fullEpisodeListLimit`) get the episodes of their current and announced
    /// seasons instead.
    public func show(id: Int) async throws(CatalogError) -> ShowDetails {
        let show: TVMazeShow = try await get(
            "shows/\(id)",
            query: [
                URLQueryItem(name: "embed[]", value: "nextepisode"),
                URLQueryItem(name: "embed[]", value: "previousepisode"),
                URLQueryItem(name: "embed[]", value: "seasons"),
            ]
        )
        var details = ShowDetails(show)
        var episodes: [Episode] = []
        if Self.estimatedEpisodeCount(of: details.seasons) <= Self.fullEpisodeListLimit {
            let all: [TVMazeEpisode] = try await get("shows/\(id)/episodes", query: [])
            episodes = all.compactMap(Episode.init)
        } else {
            for seasonID in Self.relevantSeasonIDs(of: show, now: now()) {
                let seasonEpisodes: [TVMazeEpisode] = try await get("seasons/\(seasonID)/episodes", query: [])
                episodes += seasonEpisodes.compactMap(Episode.init)
            }
        }
        details.episodes = Self.merged(episodes + [details.previousEpisode, details.nextEpisode].compactMap(\.self))
        return details
    }

    static func estimatedEpisodeCount(of seasons: [SeasonSummary]) -> Int {
        seasons.reduce(0) { $0 + ($1.episodeCount ?? assumedEpisodesPerSeason) }
    }

    public func episodes(inSeason seasonID: Int) async throws(CatalogError) -> [GuideEpisode] {
        let episodes: [TVMazeEpisode] = try await get("seasons/\(seasonID)/episodes", query: [])
        return episodes.map(GuideEpisode.init)
    }

    /// The seasons worth loading for a very long show: the ones holding the previous and next episodes,
    /// and any that haven't premiered yet. At most the three latest, to bound the request count.
    static func relevantSeasonIDs(of show: TVMazeShow, now: Date) -> [Int] {
        let seasons = show.embedded?.seasons ?? []
        let today = Self.airdateString(for: now)
        let activeNumbers = Set(
            [show.embedded?.nextepisode?.season, show.embedded?.previousepisode?.season].compactMap(\.self)
        )
        return
            seasons
            .filter { season in
                if let number = season.number, activeNumbers.contains(number) { return true }
                if let premiere = season.premiereDate, !premiere.isEmpty { return premiere > today }
                return false
            }
            .sorted { ($0.number ?? 0) < ($1.number ?? 0) }
            .suffix(3)
            .map(\.id)
    }

    /// Removes duplicates by identifier and sorts by release time.
    static func merged(_ episodes: [Episode]) -> [Episode] {
        var seen = Set<Int>()
        return
            episodes
            .filter { seen.insert($0.id).inserted }
            .sorted { ($0.airstamp, $0.id) < ($1.airstamp, $1.id) }
    }

    private static func airdateString(for date: Date) -> String {
        date.formatted(.iso8601.year().month().day().dateSeparator(.dash))
    }

    // MARK: - Transport

    private func get<Response: Decodable>(
        _ path: String,
        query: [URLQueryItem]
    ) async throws(CatalogError) -> Response {
        var url = baseURL.appending(path: path)
        if !query.isEmpty { url.append(queryItems: query) }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data = try await send(request)
        do {
            return try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw .invalidResponse
        }
    }

    private func send(_ request: URLRequest) async throws(CatalogError) -> Data {
        var attempt = 1
        while true {
            let (data, response) = try await perform(request)
            switch response.statusCode {
            case 200..<300:
                return data
            case 404:
                throw .notFound
            case 429 where attempt < maxAttempts:
                do {
                    try await sleep(retryDelay(for: response, attempt: attempt))
                } catch {
                    throw .cancelled
                }
                attempt += 1
            case 429:
                throw .rateLimited
            default:
                throw .server(statusCode: response.statusCode)
            }
        }
    }

    private func perform(_ request: URLRequest) async throws(CatalogError) -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await httpClient.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else { throw CatalogError.invalidResponse }
            return (data, httpResponse)
        } catch let error as CatalogError {
            throw error
        } catch is CancellationError {
            throw .cancelled
        } catch let error as URLError where error.code == .cancelled {
            throw .cancelled
        } catch {
            throw .offline
        }
    }

    private func retryDelay(for response: HTTPURLResponse, attempt: Int) -> Duration {
        if let header = response.value(forHTTPHeaderField: "Retry-After"),
            let seconds = Int(header.trimmingCharacters(in: .whitespaces)), seconds > 0
        {
            return .seconds(min(seconds, 30))
        }
        return .seconds(1 << (attempt - 1))
    }
}
