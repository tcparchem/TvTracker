import Foundation

/// Decides when a tracked show's catalog data is stale enough to fetch again.
public struct RefreshPolicy: Sendable {
    /// Maximum age of data for shows the user is currently watching.
    public var watchingMaxAge: Duration
    /// Maximum age of data for finished and watchlist shows. They change rarely, but a daily check
    /// means renewal and new season alerts arrive within about a day of the catalog's update.
    public var watchedMaxAge: Duration

    public init(
        watchingMaxAge: Duration = .seconds(6 * 60 * 60),
        watchedMaxAge: Duration = .seconds(24 * 60 * 60)
    ) {
        self.watchingMaxAge = watchingMaxAge
        self.watchedMaxAge = watchedMaxAge
    }

    public func needsRefresh(
        lastRefreshedAt: Date?,
        nextAirstamp: Date?,
        status: WatchStatus,
        now: Date
    ) -> Bool {
        guard let lastRefreshedAt else { return true }
        // Once the known next episode has aired, the following one is likely available.
        if let nextAirstamp, nextAirstamp <= now, lastRefreshedAt < nextAirstamp { return true }
        let maxAge = status == .watching ? watchingMaxAge : watchedMaxAge
        return now.timeIntervalSince(lastRefreshedAt) >= maxAge.timeInterval
    }
}

extension Duration {
    var timeInterval: TimeInterval {
        let (seconds, attoseconds) = components
        return TimeInterval(seconds) + TimeInterval(attoseconds) / 1e18
    }
}
