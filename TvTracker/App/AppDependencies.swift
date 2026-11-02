import AppIntents
import Foundation
import SwiftData
import SwiftUI
import TrackerKit
import UserNotifications

/// The app's object graph. The library syncs through the user's private iCloud database; the only
/// other network traffic is reading public show data from TVmaze.
final class AppDependencies {
    let modelContainer: ModelContainer
    let catalog: any ShowCatalog
    let library: ShowLibrary
    let search: ShowSearch
    let preferences: PreferencesStore
    let notifications: EpisodeNotifications
    let router = AppRouter()
    let iCloudSync: ICloudSync
    let calendarExporter: PlanCalendarExporter
    let widgets: WidgetRefresher
    #if DEBUG
        /// Every TVmaze request, for the developer menu.
        let networkLog: NetworkLog
    #endif
    private var notificationDelegate: NotificationDelegate?

    init(
        modelContainer: ModelContainer,
        catalog: any ShowCatalog,
        notificationCenter: any NotificationCenterClient,
        defaults: UserDefaults,
        networkLog: NetworkLog? = nil,
        syncsWithICloud: Bool = false,
        exportsToCalendar: Bool = false
    ) {
        iCloudSync = ICloudSync(isEnabled: syncsWithICloud)
        #if DEBUG
            self.networkLog = networkLog ?? NetworkLog()
        #endif
        self.modelContainer = modelContainer
        self.catalog = catalog
        library = ShowLibrary(modelContext: modelContainer.mainContext, catalog: catalog)
        search = ShowSearch(catalog: catalog)
        preferences = PreferencesStore(defaults: defaults)
        notifications = EpisodeNotifications(
            center: notificationCenter,
            preferences: preferences,
            modelContext: modelContainer.mainContext
        )
        calendarExporter = PlanCalendarExporter(
            modelContext: modelContainer.mainContext,
            preferences: preferences,
            defaults: defaults,
            isSupported: exportsToCalendar
        )
        widgets = WidgetRefresher(library: library, store: WidgetStore.shared())
        // Any change to the shows or the settings can change which alerts, calendar events and widget
        // items are due.
        library.onChange = { [notifications, calendarExporter, widgets] in
            notifications.setNeedsReschedule()
            calendarExporter.setNeedsSync()
            widgets.setNeedsUpdate()
        }
        preferences.onChange = { [notifications, calendarExporter] in
            notifications.setNeedsReschedule()
            calendarExporter.setNeedsSync()
        }
        library.onShowEvents = { [notifications] events in
            Task { await notifications.deliver(events) }
        }
    }

    static func makeForLaunch(arguments: [String] = ProcessInfo.processInfo.arguments) throws -> AppDependencies {
        #if DEBUG
            if arguments.contains(LaunchArgument.uiTesting) {
                return try makeSample(
                    seeded: arguments.contains(LaunchArgument.seedLibrary),
                    exportsToCalendar: arguments.contains(LaunchArgument.calendarExport)
                )
            }
        #endif
        configureImageCache()
        let networkLog: NetworkLog?
        let httpClient: any HTTPClient
        #if DEBUG
            // Debug builds record each request for the developer menu.
            let log = NetworkLog()
            networkLog = log
            httpClient = NetworkRecorder(wrapping: URLSession.shared, log: log)
        #else
            networkLog = nil
            httpClient = URLSession.shared
        #endif
        let dependencies = AppDependencies(
            modelContainer: try TrackerStore.makeContainer(syncsWithICloud: true),
            catalog: TVMazeClient(httpClient: httpClient),
            notificationCenter: SystemNotificationCenter(),
            defaults: .standard,
            networkLog: networkLog,
            syncsWithICloud: true,
            exportsToCalendar: true
        )
        dependencies.handleNotificationTaps()
        dependencies.registerIntentDependencies()
        return dependencies
    }

    /// Lets Siri and Shortcuts reach the library, settings and navigation.
    private func registerIntentDependencies() {
        let library = library
        let preferences = preferences
        let router = router
        AppDependencyManager.shared.add { library }
        AppDependencyManager.shared.add { preferences }
        AppDependencyManager.shared.add { router }
    }

    /// Refreshes episode data and alerts while the app is in the background.
    func refreshInBackground() async {
        await library.refreshShows()
        await notifications.reschedule()
    }

    /// Opens a show when the user taps one of its alerts, marks episodes watched from watch plan
    /// reminders, and shows alerts while the app is open.
    private func handleNotificationTaps() {
        SystemNotificationCenter().registerCategories()
        let delegate = NotificationDelegate(
            openShow: { [library, router] showID in
                if let show = library.trackedShow(id: showID) { router.open(show) }
            },
            markWatched: { [library] showID, episodeID in
                if let show = library.trackedShow(id: showID) {
                    library.setEpisode(episodeID, watched: true, for: show)
                }
            }
        )
        UNUserNotificationCenter.current().delegate = delegate
        notificationDelegate = delegate
    }

    /// Posters are loaded through `URLSession.shared`, so a roomy shared cache keeps them on disk
    /// between launches instead of downloading them again.
    private static func configureImageCache() {
        URLCache.shared = URLCache(memoryCapacity: 32 * 1024 * 1024, diskCapacity: 256 * 1024 * 1024)
    }
}

/// Receives taps on episode alerts.
nonisolated final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    private let openShow: @MainActor @Sendable (Int) -> Void
    private let markWatched: @MainActor @Sendable (_ showID: Int, _ episodeID: Int) -> Void

    init(
        openShow: @escaping @MainActor @Sendable (Int) -> Void,
        markWatched: @escaping @MainActor @Sendable (_ showID: Int, _ episodeID: Int) -> Void
    ) {
        self.openShow = openShow
        self.markWatched = markWatched
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let userInfo = response.notification.request.content.userInfo
        guard let showID = userInfo[SystemNotificationCenter.showIDKey] as? Int else { return }
        if response.actionIdentifier == SystemNotificationCenter.markWatchedAction,
            let episodeID = userInfo[SystemNotificationCenter.episodeIDKey] as? Int
        {
            await markWatched(showID, episodeID)
        } else {
            await openShow(showID)
        }
    }
}

#if DEBUG
    /// Launch arguments understood by debug builds, used by the UI tests.
    enum LaunchArgument {
        /// Use an in-memory store, the offline sample catalog and in-memory notifications.
        static let uiTesting = "-ui-testing"
        /// Start with the sample shows already tracked.
        static let seedLibrary = "-seed-library"
        /// Export watch plans to the real Calendar app, for checking EventKit on a simulator.
        static let calendarExport = "-calendar-export"
    }

    extension AppDependencies {
        /// Dependencies backed by an in-memory store and made-up shows, for previews and UI tests.
        static func makeSample(seeded: Bool, exportsToCalendar: Bool = false) throws -> AppDependencies {
            let catalog = SampleCatalog()
            let defaultsSuite = "TvTracker.sample"
            let defaults = UserDefaults(suiteName: defaultsSuite) ?? .standard
            defaults.removePersistentDomain(forName: defaultsSuite)
            if exportsToCalendar { defaults.set(true, forKey: PlanCalendarExporter.enabledKey) }
            // View choices kept in standard defaults, such as calendar filters, start fresh too.
            for key in ["calendar.showsReleases", "calendar.showsPlans"] {
                UserDefaults.standard.removeObject(forKey: key)
            }
            let dependencies = AppDependencies(
                modelContainer: try TrackerStore.makeContainer(inMemory: true),
                catalog: catalog,
                notificationCenter: InMemoryNotificationCenter(),
                defaults: defaults,
                networkLog: .sample(),
                exportsToCalendar: exportsToCalendar
            )
            if seeded {
                try catalog.seedLibrary(in: dependencies.modelContainer.mainContext)
            }
            return dependencies
        }
    }
#endif

extension View {
    func appDependencies(_ dependencies: AppDependencies) -> some View {
        environment(dependencies.library)
            .environment(dependencies.search)
            .environment(dependencies.preferences)
            .environment(dependencies.notifications)
            .environment(dependencies.router)
            .environment(dependencies.iCloudSync)
            .environment(dependencies.calendarExporter)
            .environment(\.widgetRefresher, dependencies.widgets)
            .environment(\.showCatalog, dependencies.catalog)
            .modelContainer(dependencies.modelContainer)
            .debugEnvironment(dependencies)
    }

    @ViewBuilder
    private func debugEnvironment(_ dependencies: AppDependencies) -> some View {
        #if DEBUG
            environment(dependencies.networkLog)
        #else
            self
        #endif
    }
}

extension EnvironmentValues {
    /// Where on-demand show data, such as the episode guide, comes from.
    @Entry var showCatalog: any ShowCatalog = TVMazeClient()
}

extension EnvironmentValues {
    @Entry var widgetRefresher: WidgetRefresher? = nil
}
