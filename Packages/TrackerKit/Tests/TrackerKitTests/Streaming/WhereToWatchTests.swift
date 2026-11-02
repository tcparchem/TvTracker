import Foundation
import Synchronization
import Testing

@testable import TrackerKit

/// A provider catalog whose answers tests set, and which counts requests.
private final class StubProviders: WatchProviderCatalog {
    private let state = Mutex<(result: Result<WatchAvailability?, CatalogError>, requests: [String])>(
        (.success(nil), []))

    var requests: [String] { state.withLock { $0.requests } }

    func answer(_ result: Result<WatchAvailability?, CatalogError>) {
        state.withLock { $0.result = result }
    }

    func availability(imdbID: String, region: String) async throws(CatalogError) -> WatchAvailability? {
        let result = state.withLock { state in
            state.requests.append("\(imdbID) \(region)")
            return state.result
        }
        return try result.get()
    }
}

@MainActor
@Suite("Where to watch")
struct WhereToWatchTests {
    private let providers = StubProviders()
    private let netflix = WatchAvailability(region: "GB", stream: [WatchProvider(id: 8, name: "Netflix")])

    @Test func loadsInTheRegionAndKeepsCurrentResults() async {
        var now = Date.iso("2026-11-01T12:00:00Z")
        let whereToWatch = WhereToWatch(catalog: providers, region: "GB", now: { now })
        providers.answer(.success(netflix))

        #expect(whereToWatch.state(forIMDbID: "tt1") == nil)
        await whereToWatch.load(imdbID: "tt1")
        await whereToWatch.load(imdbID: "tt1")

        #expect(whereToWatch.state(forIMDbID: "tt1") == .loaded(netflix))
        #expect(providers.requests == ["tt1 GB"], "A current result is not loaded again")

        now = now.addingTimeInterval(7 * 60 * 60)
        await whereToWatch.load(imdbID: "tt1")
        #expect(providers.requests.count == 2, "An old result is loaded again")
    }

    @Test func unknownShowsAreNotListed() async {
        let whereToWatch = WhereToWatch(catalog: providers, region: "US")

        await whereToWatch.load(imdbID: "tt2")

        #expect(whereToWatch.state(forIMDbID: "tt2") == .notListed)
    }

    @Test func failuresAreShownAndRetried() async {
        let whereToWatch = WhereToWatch(catalog: providers, region: "US")
        providers.answer(.failure(.offline))

        await whereToWatch.load(imdbID: "tt3")
        #expect(whereToWatch.state(forIMDbID: "tt3") == .failed(.offline))

        providers.answer(.success(netflix))
        await whereToWatch.load(imdbID: "tt3")
        #expect(whereToWatch.state(forIMDbID: "tt3") == .loaded(netflix))
    }

    @Test func cancelledLoadsLeaveNoState() async {
        let whereToWatch = WhereToWatch(catalog: providers, region: "US")
        providers.answer(.failure(.cancelled))

        await whereToWatch.load(imdbID: "tt4")

        #expect(whereToWatch.state(forIMDbID: "tt4") == nil)
    }

    @Test func regionComesFromTheLocale() {
        #expect(WhereToWatch.region(for: Locale(identifier: "en_GB")) == "GB")
        #expect(WhereToWatch.region(for: Locale(identifier: "fr_CA")) == "CA")
        #expect(WhereToWatch.region(for: Locale(identifier: "en")) == "US")
        #expect(WhereToWatch.region(for: Locale(identifier: "es_419")) == "US", "Not a country")
    }
}
