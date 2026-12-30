import Foundation

/// How far the user is through a show, worked out from which episodes they've marked watched.
public struct WatchProgress: Equatable, Sendable {
    /// Every known episode in viewing order: by season, then episode number.
    public let episodes: [Episode]
    public let watchedIDs: Set<Int>
    public let now: Date

    public init(episodes: [Episode], watchedIDs: Set<Int>, now: Date) {
        self.episodes = episodes.sorted(by: Self.viewingOrder)
        self.watchedIDs = watchedIDs
        self.now = now
    }

    /// Episodes that have been released.
    public var airedEpisodes: [Episode] {
        episodes.filter { $0.airstamp <= now }
    }

    /// Released episodes the user has watched.
    public var watchedCount: Int {
        airedEpisodes.count { watchedIDs.contains($0.id) }
    }

    public var hasStarted: Bool {
        episodes.contains { watchedIDs.contains($0.id) }
    }

    /// The episode to watch next: the first unwatched one after the last one watched, so skipping an
    /// episode doesn't hold the user back. The first episode when nothing is watched yet.
    public var nextUp: Episode? {
        let start = episodes.lastIndex { watchedIDs.contains($0.id) }.map { $0 + 1 } ?? 0
        return episodes[start...].first { !watchedIDs.contains($0.id) }
    }

    /// `nextUp`, but only when it has already been released.
    public var nextAiredUp: Episode? {
        nextUp.flatMap { $0.airstamp <= now ? $0 : nil }
    }

    /// Released episodes from `nextUp` on that the user hasn't watched.
    public var remainingCount: Int {
        guard let nextUp, let start = episodes.firstIndex(of: nextUp) else { return 0 }
        return episodes[start...].count { $0.airstamp <= now && !watchedIDs.contains($0.id) }
    }

    /// The season that's part way through its release: some episodes are out, and more are listed.
    public var ongoingSeason: Int? {
        let released = Set(airedEpisodes.compactMap(\.season))
        return episodes.last { $0.airstamp > now && $0.season.map(released.contains) == true }?.season
    }

    /// Released episodes the user still has to watch. Before anything is checked off, only those of the
    /// ongoing season count, so a long-running show doesn't count its whole back catalog.
    public var behindCount: Int {
        if hasStarted { return remainingCount }
        guard let ongoingSeason else { return 0 }
        return airedEpisodes.count { $0.season == ongoingSeason }
    }

    /// `true` once the user has watched everything released so far.
    public var isCaughtUp: Bool {
        hasStarted && nextAiredUp == nil
    }

    /// `true` once the user has watched everything, and no more episodes are listed.
    public var isFinished: Bool {
        hasStarted && nextUp == nil
    }

    /// The identifiers of `episodeID` and every episode before it in viewing order. Only `episodeID`
    /// when it isn't a known episode.
    public func episodeIDs(through episodeID: Int) -> [Int] {
        guard let index = episodes.firstIndex(where: { $0.id == episodeID }) else { return [episodeID] }
        return episodes[...index].map(\.id)
    }

    static func viewingOrder(_ lhs: Episode, _ rhs: Episode) -> Bool {
        (lhs.season ?? 0, lhs.number ?? .max, lhs.airstamp, lhs.id)
            < (rhs.season ?? 0, rhs.number ?? .max, rhs.airstamp, rhs.id)
    }
}
