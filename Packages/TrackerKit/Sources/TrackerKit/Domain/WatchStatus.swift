/// Where a tracked show sits in the user's lists.
public enum WatchStatus: String, Codable, Sendable, CaseIterable, Identifiable {
    /// Recommended or saved for later, not started yet.
    case wantToWatch
    case watching
    case watched

    public var id: Self { self }
}
