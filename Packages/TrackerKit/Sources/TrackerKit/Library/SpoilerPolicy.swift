import Foundation

/// Decides which episode details could spoil a show the user hasn't caught up on.
public enum SpoilerPolicy {
    /// `true` when an episode's title and summary should be hidden: it isn't watched and it comes after
    /// the user's next episode. The next episode itself stays visible so the app remains usable.
    public static func hidesDetails(of episodeID: Int, in progress: WatchProgress, isEnabled: Bool) -> Bool {
        guard isEnabled, !progress.watchedIDs.contains(episodeID) else { return false }
        return progress.nextUp?.id != episodeID
    }

    /// The identifiers of every known episode whose details should be hidden.
    public static func hiddenEpisodeIDs(in progress: WatchProgress, isEnabled: Bool) -> Set<Int> {
        guard isEnabled else { return [] }
        return Set(progress.episodes.map(\.id).filter { hidesDetails(of: $0, in: progress, isEnabled: true) })
    }
}

/// How the app shows information, kept on each device.
public struct DisplayPreferences: Codable, Equatable, Sendable {
    /// Hides titles and summaries of episodes after the user's next one.
    public var hidesSpoilers = true

    public init() {}

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        hidesSpoilers = try container.decodeIfPresent(Bool.self, forKey: .hidesSpoilers) ?? true
    }
}
