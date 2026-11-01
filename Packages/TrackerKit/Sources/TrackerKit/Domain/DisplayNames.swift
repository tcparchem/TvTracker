import Foundation

extension RunStatus {
    public var localizedName: String {
        switch self {
        case .running: String(localized: "Returning Series", bundle: .module)
        case .ended: String(localized: "Ended", bundle: .module)
        case .toBeDetermined: String(localized: "Awaiting Renewal", bundle: .module)
        case .inDevelopment: String(localized: "In Development", bundle: .module)
        case .unknown: String(localized: "Status Unknown", bundle: .module)
        }
    }
}

extension WatchStatus {
    public var localizedName: String {
        switch self {
        case .wantToWatch: String(localized: "Watchlist", bundle: .module)
        case .watching: String(localized: "Watching", bundle: .module)
        case .watched: String(localized: "Watched", bundle: .module)
        }
    }
}

extension SeasonSummary {
    /// "Season 3", or the season's own name when it has no number.
    public var title: String {
        if let number { return String(localized: "Season \(number)", bundle: .module) }
        if let name, !name.isEmpty { return name }
        return String(localized: "Specials", bundle: .module)
    }
}

extension GuideEpisode {
    /// "E5", or "Special" for episodes without a number.
    public var shortCode: String {
        number.map { "E\($0)" } ?? String(localized: "Special", bundle: .module)
    }
}
