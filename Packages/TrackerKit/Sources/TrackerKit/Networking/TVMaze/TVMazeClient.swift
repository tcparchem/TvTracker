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

    public init(
        baseURL: URL = Self.defaultBaseURL,
        httpClient: any HTTPClient = URLSession.shared,
        maxAttempts: Int = 4,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.baseURL = baseURL
        self.httpClient = httpClient
        self.maxAttempts = max(1, maxAttempts)
        self.sleep = sleep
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

    public func show(id: Int) async throws(CatalogError) -> ShowDetails {
        let show: TVMazeShow = try await get(
            "shows/\(id)",
            query: [
                URLQueryItem(name: "embed[]", value: "nextepisode"),
                URLQueryItem(name: "embed[]", value: "previousepisode"),
            ]
        )
        return ShowDetails(show)
    }

    // MARK: - Transport

    private func get<Response: Decodable>(
        _ path: String,
        query: [URLQueryItem]
    ) async throws(CatalogError) -> Response {
        var request = URLRequest(url: baseURL.appending(path: path).appending(queryItems: query))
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
