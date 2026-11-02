import Foundation
import Observation

/// Where shows stream in the user's region, loaded on demand and kept for a few hours.
///
/// The results are not stored, because the offers change often.
@MainActor
@Observable
public final class WhereToWatch {
    public enum State: Equatable, Sendable {
        case loading
        case loaded(WatchAvailability)
        /// The catalog doesn't know the show.
        case notListed
        case failed(CatalogError)
    }

    /// How long a result stays current.
    public static let maximumAge: Duration = .seconds(6 * 60 * 60)

    public let region: String
    public private(set) var states: [String: State] = [:]

    @ObservationIgnored private let catalog: any WatchProviderCatalog
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var loadedAt: [String: Date] = [:]

    public init(catalog: any WatchProviderCatalog, region: String, now: @escaping () -> Date = { .now }) {
        self.catalog = catalog
        self.region = region
        self.now = now
    }

    /// The region code for a locale, such as `GB`. Falls back to `US`, because TMDB has the most
    /// data for it.
    public nonisolated static func region(for locale: Locale) -> String {
        guard let code = locale.region?.identifier, code.wholeMatch(of: /[A-Z]{2}/) != nil else { return "US" }
        return code
    }

    public func state(forIMDbID imdbID: String) -> State? {
        states[imdbID]
    }

    /// Loads where the show streams, unless a current result or a request is already there.
    public func load(imdbID: String) async {
        switch states[imdbID] {
        case .loading:
            return
        case .loaded, .notListed:
            if let loadedAt = loadedAt[imdbID], now().timeIntervalSince(loadedAt) < Self.maximumAge.seconds {
                return
            }
        case .failed, nil:
            break
        }
        if states[imdbID] == nil { states[imdbID] = .loading }
        do {
            let availability = try await catalog.availability(imdbID: imdbID, region: region)
            states[imdbID] = availability.map(State.loaded) ?? .notListed
            loadedAt[imdbID] = now()
        } catch .cancelled {
            if states[imdbID] == .loading { states[imdbID] = nil }
        } catch {
            states[imdbID] = .failed(error)
        }
    }
}

extension Duration {
    fileprivate var seconds: TimeInterval {
        TimeInterval(components.seconds) + TimeInterval(components.attoseconds) / 1e18
    }
}
