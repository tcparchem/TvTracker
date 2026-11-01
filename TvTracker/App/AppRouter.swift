import Observation
import TrackerKit

/// Which tab is showing and what's pushed on the Watching tab, so alerts can deep-link to a show.
@Observable
final class AppRouter {
    enum AppTab: Hashable {
        case watching
        case calendar
        case watchlist
        case watched
        case search
    }

    var selectedTab = AppTab.watching
    var watchingPath: [TrackedShow] = []

    func open(_ show: TrackedShow) {
        selectedTab = .watching
        watchingPath = [show]
    }
}
