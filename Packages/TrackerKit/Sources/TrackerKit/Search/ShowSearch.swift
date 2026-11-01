import Foundation
import Observation

/// Search-as-you-type state for finding shows to track.
@MainActor
@Observable
public final class ShowSearch {
    public enum Phase: Equatable {
        /// Nothing has been searched for yet.
        case idle
        case searching
        case results([ShowDetails])
        case failed(CatalogError)
    }

    public var query = ""
    public private(set) var phase: Phase = .idle

    @ObservationIgnored private let catalog: any ShowCatalog
    @ObservationIgnored private let debounce: Duration
    @ObservationIgnored private let sleep: @Sendable (Duration) async throws -> Void

    public init(
        catalog: any ShowCatalog,
        debounce: Duration = .milliseconds(350),
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.catalog = catalog
        self.debounce = debounce
        self.sleep = sleep
    }

    /// Searches for the current query after a short pause in typing.
    ///
    /// Call from `.task(id: query)` so typing cancels the previous search; a cancelled search
    /// never overwrites newer results.
    public func search() async {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            phase = .idle
            return
        }
        do {
            try await sleep(debounce)
        } catch {
            return
        }
        await run(query)
    }

    /// Searches for the current query immediately, such as when the user taps retry.
    public func retry() async {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        await run(query)
    }

    private func run(_ query: String) async {
        if case .results = phase {
            // Keep showing the previous results while the next ones load, to avoid flicker.
        } else {
            phase = .searching
        }
        do {
            let results = try await catalog.searchShows(matching: query)
            guard !Task.isCancelled else { return }
            phase = .results(results)
        } catch {
            guard !Task.isCancelled, error != .cancelled else { return }
            phase = .failed(error)
        }
    }
}
