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
        case .watching: String(localized: "Watching", bundle: .module)
        case .watched: String(localized: "Watched", bundle: .module)
        }
    }
}
