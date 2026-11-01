import Foundation

/// A read-only source of show information.
public protocol ShowCatalog: Sendable {
    /// Searches shows by name. Results don't include episode information.
    func searchShows(matching query: String) async throws(CatalogError) -> [ShowDetails]

    /// Fetches a show including its next and previous episodes, seasons and current episodes.
    func show(id: Int) async throws(CatalogError) -> ShowDetails

    /// Fetches every episode of one season, in order, for the episode guide.
    func episodes(inSeason seasonID: Int) async throws(CatalogError) -> [GuideEpisode]
}

public enum CatalogError: Error, Equatable, Sendable {
    /// The device is offline or the request couldn't reach the server.
    case offline
    /// The server kept rejecting requests because of rate limiting.
    case rateLimited
    case notFound
    case server(statusCode: Int)
    case invalidResponse
    case cancelled
}

extension CatalogError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .offline:
            String(localized: "You appear to be offline.", bundle: .module)
        case .rateLimited:
            String(localized: "The show database is busy. Try again in a moment.", bundle: .module)
        case .notFound:
            String(localized: "The show couldn't be found.", bundle: .module)
        case .server:
            String(localized: "The show database is unavailable right now.", bundle: .module)
        case .invalidResponse:
            String(localized: "The show database sent an unexpected response.", bundle: .module)
        case .cancelled:
            String(localized: "The request was cancelled.", bundle: .module)
        }
    }
}
