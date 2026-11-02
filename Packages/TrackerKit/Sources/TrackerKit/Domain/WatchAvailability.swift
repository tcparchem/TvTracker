import Foundation

/// A streaming service, store, or channel that offers a show.
public struct WatchProvider: Equatable, Hashable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var logoURL: URL?

    public init(id: Int, name: String, logoURL: URL? = nil) {
        self.id = id
        self.name = name
        self.logoURL = logoURL
    }
}

/// Where a show is available in one region.
public struct WatchAvailability: Equatable, Sendable {
    /// The ISO 3166-1 region code, such as `US`.
    public var region: String
    /// The page that lists every option, with links to each provider.
    public var link: URL?
    /// Included with a subscription.
    public var stream: [WatchProvider]
    /// Free, with or without ads.
    public var free: [WatchProvider]
    public var buy: [WatchProvider]
    public var rent: [WatchProvider]

    public init(
        region: String,
        link: URL? = nil,
        stream: [WatchProvider] = [],
        free: [WatchProvider] = [],
        buy: [WatchProvider] = [],
        rent: [WatchProvider] = []
    ) {
        self.region = region
        self.link = link
        self.stream = stream
        self.free = free
        self.buy = buy
        self.rent = rent
    }

    public var isEmpty: Bool {
        stream.isEmpty && free.isEmpty && buy.isEmpty && rent.isEmpty
    }

    /// Stores that sell or rent the show, each one time, in order.
    public var purchase: [WatchProvider] {
        var seen = Set<Int>()
        return (buy + rent).filter { seen.insert($0.id).inserted }
    }
}

/// A read-only source of where shows stream.
public protocol WatchProviderCatalog: Sendable {
    /// Where the show with an IMDb identifier, such as `tt4574334`, is available in `region`.
    /// `nil` when the catalog doesn't know the show.
    func availability(imdbID: String, region: String) async throws(CatalogError) -> WatchAvailability?
}
