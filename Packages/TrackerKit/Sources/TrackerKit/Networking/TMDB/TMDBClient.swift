import Foundation

/// A `WatchProviderCatalog` backed by The Movie Database (TMDB) API, which gets its streaming data
/// from JustWatch.
///
/// TMDB needs an API Read Access Token. It finds the show by its IMDb identifier, then reads its
/// watch providers.
public struct TMDBClient: WatchProviderCatalog {
    public static let defaultBaseURL = URL(string: "https://api.themoviedb.org/3")!
    static let logoBaseURL = URL(string: "https://image.tmdb.org/t/p/w92")!

    private let baseURL: URL
    private let accessToken: String
    private let transport: APITransport

    public init(
        accessToken: String,
        baseURL: URL = Self.defaultBaseURL,
        httpClient: any HTTPClient = URLSession.shared,
        maxAttempts: Int = 3,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.accessToken = accessToken
        self.baseURL = baseURL
        transport = APITransport(httpClient: httpClient, maxAttempts: maxAttempts, sleep: sleep)
    }

    /// The token from a build setting, or `nil` when the build has none.
    ///
    /// An unset setting leaves the value empty, or as the literal `$(NAME)` if the setting is unknown.
    public static func accessToken(fromBuildSetting value: Any?) -> String? {
        guard let token = (value as? String)?.trimmingCharacters(in: .whitespaces),
            !token.isEmpty, !token.hasPrefix("$(")
        else { return nil }
        return token
    }

    public func availability(imdbID: String, region: String) async throws(CatalogError) -> WatchAvailability? {
        let found: TMDBFindResponse = try await get(
            "find/\(imdbID)",
            query: [URLQueryItem(name: "external_source", value: "imdb_id")]
        )
        guard let showID = found.tvResults.first?.id else { return nil }
        let providers: TMDBWatchProvidersResponse = try await get("tv/\(showID)/watch/providers", query: [])
        guard let options = providers.results[region] else { return WatchAvailability(region: region) }
        return WatchAvailability(
            region: region,
            link: options.link.flatMap(URL.init(string:)),
            stream: Self.providers(options.flatrate),
            free: Self.providers((options.free ?? []) + (options.ads ?? [])),
            buy: Self.providers(options.buy),
            rent: Self.providers(options.rent)
        )
    }

    /// Providers in TMDB's display order, each one time.
    static func providers(_ items: [TMDBProvider]?) -> [WatchProvider] {
        var seen = Set<Int>()
        return (items ?? [])
            .sorted { ($0.displayPriority ?? .max, $0.providerID) < ($1.displayPriority ?? .max, $1.providerID) }
            .filter { seen.insert($0.providerID).inserted }
            .map { item in
                WatchProvider(
                    id: item.providerID,
                    name: item.providerName,
                    logoURL: item.logoPath.map { logoBaseURL.appending(path: $0) }
                )
            }
    }

    private func get<Response: Decodable>(
        _ path: String,
        query: [URLQueryItem]
    ) async throws(CatalogError) -> Response {
        var url = baseURL.appending(path: path)
        if !query.isEmpty { url.append(queryItems: query) }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        return try await transport.get(request)
    }
}
