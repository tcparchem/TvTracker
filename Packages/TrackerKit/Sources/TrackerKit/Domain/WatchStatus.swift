/// How far along the user is with a tracked show.
public enum WatchStatus: String, Codable, Sendable, CaseIterable, Identifiable {
    case watching
    case watched

    public var id: Self { self }
}
