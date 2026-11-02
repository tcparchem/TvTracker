import CloudKit
import Combine
import CoreData
import SwiftUI
import TrackerKit

struct RootView: View {
    @Environment(ShowLibrary.self) private var library
    @Environment(EpisodeNotifications.self) private var notifications
    @Environment(AppRouter.self) private var router
    @Environment(ICloudSync.self) private var iCloudSync
    @Environment(PlanCalendarExporter.self) private var calendarExporter
    @Environment(\.widgetRefresher) private var widgets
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
        .watchPlanner()
        .developerMenuOnShake()
        .task(id: scenePhase) {
            switch scenePhase {
            case .active:
                // Apply episodes marked watched in a widget, then catch up on new episodes.
                widgets?.applyWidgetChanges()
                await library.refreshShows()
                await notifications.requestAuthorizationIfNeeded()
                notifications.setNeedsReschedule()
                // Plans may have changed on another device while the app was closed.
                calendarExporter.setNeedsSync()
                widgets?.setNeedsUpdate()
                if !ProcessInfo.processInfo.arguments.contains("-ui-testing") {
                    await ShowIndexing.update(with: library)
                }
            case .background:
                await BackgroundRefresh.schedule()
            default:
                break
            }
        }
        .onOpenURL { url in
            open(url)
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
            // Alert text includes local times, so it must be rewritten for the new time zone.
            notifications.setNeedsReschedule()
        }
        .onReceive(
            NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange).receive(on: RunLoop.main)
        ) { _ in
            // Another device changed the library through iCloud.
            library.mergeDuplicates()
            notifications.setNeedsReschedule()
            calendarExporter.setNeedsSync()
        }
        .onReceive(NotificationCenter.default.publisher(for: .CKAccountChanged).receive(on: RunLoop.main)) { _ in
            Task { await iCloudSync.refreshStatus() }
        }
        .task {
            await iCloudSync.refreshStatus()
        }
    }

    /// Opens links from widgets (`tvtracker://show/<id>`) and calendar events (`tvtracker://plan/<id>`).
    private func open(_ url: URL) {
        guard url.scheme == "tvtracker" else { return }
        let value = url.lastPathComponent
        switch url.host() {
        case "show":
            if let id = Int(value), let show = library.trackedShow(id: id) { router.open(show) }
        case "plan":
            let planID = UUID(uuidString: value)
            if let show = library.allShows().first(where: { $0.watchPlans.contains { $0.id == planID } }) {
                router.open(show)
            }
        default:
            break
        }
    }

    private func findShows() {
        router.selectedTab = .search
    }
}

#Preview(traits: .sampleLibrary) {
    RootView()
}
