/// Why a finished show is worth watching again.
public enum ShowComeback: Equatable, Sendable {
    /// Episodes are listed after the last one watched. This is the first of them.
    case episodes(Episode)
    /// A season is announced, but its episodes aren't listed yet.
    case season(Int)

    /// `true` when what's new is a whole season, not the rest of one.
    public var isNewSeason: Bool {
        switch self {
        case .episodes(let first): first.number == 1
        case .season: true
        }
    }
}
