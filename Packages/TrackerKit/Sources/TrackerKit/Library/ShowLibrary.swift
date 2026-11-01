import Foundation
import OSLog
import Observation
import SwiftData

/// The single place that changes the user's tracked shows and keeps them up to date with the catalog.
@MainActor
@Observable
public final class ShowLibrary {
    /// `true` while a batch refresh is running.
    public private(set) var isRefreshing = false
    /// The error from the most recent batch refresh, cleared by the next successful one.
    public private(set) var lastRefreshError: CatalogError?
    /// Called after every saved change, such as to reschedule notifications.
    @ObservationIgnored public var onChange: (() -> Void)?
    /// Called with renewals and new seasons found while refreshing.
    @ObservationIgnored public var onShowEvents: (([ShowEvent]) -> Void)?

    @ObservationIgnored private let modelContext: ModelContext
    @ObservationIgnored private let catalog: any ShowCatalog
    @ObservationIgnored private let policy: RefreshPolicy
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let maxConcurrentRequests: Int
    @ObservationIgnored private let logger = Logger(subsystem: "TrackerKit", category: "ShowLibrary")

    public init(
        modelContext: ModelContext,
        catalog: any ShowCatalog,
        policy: RefreshPolicy = RefreshPolicy(),
        maxConcurrentRequests: Int = 4,
        now: @escaping () -> Date = { .now }
    ) {
        self.modelContext = modelContext
        self.catalog = catalog
        self.policy = policy
        self.maxConcurrentRequests = max(1, maxConcurrentRequests)
        self.now = now
    }

    // MARK: - Queries

    public func trackedShow(id: Int) -> TrackedShow? {
        var descriptor = FetchDescriptor<TrackedShow>(predicate: #Predicate { $0.showID == id })
        descriptor.fetchLimit = 1
        return (try? modelContext.fetch(descriptor))?.first
    }

    // MARK: - Changes

    /// Starts tracking a show, or updates its status if it's already tracked.
    ///
    /// The show is saved immediately from `details`, then refreshed from the catalog so it gets
    /// episode information, which search results don't include. A failed refresh is retried the
    /// next time stale shows are refreshed.
    ///
    /// - Parameter recommendedBy: Who suggested the show, such as a friend's name.
    @discardableResult
    public func track(
        _ details: ShowDetails,
        as status: WatchStatus,
        recommendedBy: String? = nil
    ) async -> TrackedShow {
        if let existing = trackedShow(id: details.id) {
            existing.setWatchStatus(status, at: now())
            if let recommendedBy = Self.trimmed(recommendedBy) { existing.recommendedBy = recommendedBy }
            save()
            return existing
        }
        let show = TrackedShow(details: details, status: status, addedAt: now())
        show.recommendedBy = Self.trimmed(recommendedBy)
        modelContext.insert(show)
        save()
        do {
            try await refresh(show)
        } catch {
            logger.notice("Couldn't load details for new show \(details.id): \(String(describing: error))")
        }
        return show
    }

    public func setStatus(_ status: WatchStatus, for show: TrackedShow) {
        show.setWatchStatus(status, at: now())
        save()
    }

    public func setCustomPlatformName(_ name: String?, for show: TrackedShow) {
        show.customPlatformName = Self.trimmed(name)
        save()
    }

    public func setRecommendedBy(_ name: String?, for show: TrackedShow) {
        show.recommendedBy = Self.trimmed(name)
        save()
    }

    public func setNotificationsEnabled(_ isEnabled: Bool, for show: TrackedShow) {
        show.notificationsEnabled = isEnabled
        save()
    }

    public func remove(_ show: TrackedShow) {
        modelContext.delete(show)
        save()
    }

    // MARK: - Refreshing

    /// Fetches the latest catalog data for one show.
    public func refresh(_ show: TrackedShow) async throws(CatalogError) {
        let details = try await catalog.show(id: show.showID)
        guard !show.isDeleted else { return }
        let events = update(show, with: details)
        save()
        if !events.isEmpty { onShowEvents?(events) }
    }

    /// Refreshes every show whose data is stale, or every show when `force` is `true`.
    ///
    /// Requests run in parallel up to a small limit to stay within the catalog's rate limits.
    public func refreshShows(force: Bool = false) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        let currentDate = now()
        let shows = (try? modelContext.fetch(FetchDescriptor<TrackedShow>())) ?? []
        let ids =
            shows
            .filter { show in
                force
                    || policy.needsRefresh(
                        lastRefreshedAt: show.lastRefreshedAt,
                        nextAirstamp: show.nextAirstamp,
                        status: show.watchStatus,
                        now: currentDate
                    )
            }
            .map(\.showID)
        guard !ids.isEmpty else {
            lastRefreshError = nil
            return
        }

        var firstError: CatalogError?
        var events: [ShowEvent] = []
        await withTaskGroup(of: (Int, Result<ShowDetails, CatalogError>).self) { group in
            let catalog = self.catalog
            var pending = ids.makeIterator()
            func enqueueNext() {
                guard let id = pending.next() else { return }
                group.addTask {
                    do throws(CatalogError) {
                        return (id, .success(try await catalog.show(id: id)))
                    } catch {
                        return (id, .failure(error))
                    }
                }
            }
            for _ in 0..<maxConcurrentRequests { enqueueNext() }

            for await (id, result) in group {
                switch result {
                case .success(let details):
                    if let show = trackedShow(id: id) {
                        events += update(show, with: details)
                    }
                case .failure(let error):
                    logger.notice("Couldn't refresh show \(id): \(String(describing: error))")
                    if error != .cancelled, firstError == nil { firstError = error }
                }
                enqueueNext()
            }
        }
        save()
        lastRefreshError = firstError
        if !events.isEmpty { onShowEvents?(events) }
    }

    /// Applies fresh catalog data and reports any renewal or new season since the last refresh.
    private func update(_ show: TrackedShow, with details: ShowDetails) -> [ShowEvent] {
        let before = SeasonSnapshot(runStatus: show.runStatus, seasons: show.seasons)
        // Never-refreshed shows have nothing to compare against, so they can't have news.
        let hasBaseline = show.lastRefreshedAt != nil
        show.apply(details)
        show.lastRefreshedAt = now()
        guard hasBaseline else { return [] }
        let today = now().formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        return SeasonChangeDetector.events(from: before, to: details, today: today).map { kind in
            ShowEvent(showID: show.showID, showName: show.name, kind: kind)
        }
    }

    private static func trimmed(_ text: String?) -> String? {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed?.isEmpty == false ? trimmed : nil
    }

    private func save() {
        do {
            try modelContext.save()
        } catch {
            logger.error("Couldn't save the library: \(error.localizedDescription)")
        }
        onChange?()
    }
}
