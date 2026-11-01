import SwiftUI
import TrackerKit

struct RootView: View {
    @Environment(ShowLibrary.self) private var library
    @Environment(EpisodeNotifications.self) private var notifications
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.selectedTab) {
            Tab("Watching", systemImage: "play.tv", value: .watching) {
                WatchingView(findShows: findShows)
            }
            Tab("Calendar", systemImage: "calendar", value: .calendar) {
                CalendarView(findShows: findShows)
            }
            Tab("Watchlist", systemImage: "bookmark", value: .watchlist) {
                WatchlistView(findShows: findShows)
            }
            Tab("Watched", systemImage: "checkmark.circle", value: .watched) {
                WatchedView(findShows: findShows)
            }
            Tab(value: .search, role: .search) {
                SearchView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .developerMenuOnShake()
        .task(id: scenePhase) {
            switch scenePhase {
            case .active:
                // Catch up on new episodes whenever the app comes to the foreground.
                await library.refreshShows()
                await notifications.requestAuthorizationIfNeeded()
                notifications.setNeedsReschedule()
            case .background:
                await BackgroundRefresh.schedule()
            default:
                break
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
            // Alert text includes local times, so it must be rewritten for the new time zone.
            notifications.setNeedsReschedule()
        }
    }

    private func findShows() {
        router.selectedTab = .search
    }
}

#Preview(traits: .sampleLibrary) {
    RootView()
}
