import Foundation
import SwiftData
import SwiftUI
import TrackerKit
import UserNotifications

/// The app's object graph. Everything lives on this device; the only network traffic is reading
/// public show data from TVmaze.
final class AppDependencies {
    let modelContainer: ModelContainer
    let catalog: any ShowCatalog
    let library: ShowLibrary
    let search: ShowSearch
    let preferences: PreferencesStore
    let notifications: EpisodeNotifications
    let router = AppRouter()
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
        networkLog: NetworkLog? = nil
    ) {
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
        // Any change to the shows or the alert settings can change which alerts are due.
        library.onChange = { [notifications] in notifications.setNeedsReschedule() }
        preferences.onChange = { [notifications] in notifications.setNeedsReschedule() }
        library.onShowEvents = { [notifications] events in
            Task { await notifications.deliver(events) }
        }
    }

    static func makeForLaunch(arguments: [String] = ProcessInfo.processInfo.arguments) throws -> AppDependencies {
        #if DEBUG
            if arguments.contains(LaunchArgument.uiTesting) {
                return try makeSample(seeded: arguments.contains(LaunchArgument.seedLibrary))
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
            modelContainer: try TrackerStore.makeContainer(),
            catalog: TVMazeClient(httpClient: httpClient),
            notificationCenter: SystemNotificationCenter(),
            defaults: .standard,
            networkLog: networkLog
        )
        dependencies.handleNotificationTaps()
        return dependencies
    }

    /// Refreshes episode data and alerts while the app is in the background.
    func refreshInBackground() async {
        await library.refreshShows()
        await notifications.reschedule()
    }

    /// Opens a show when the user taps one of its alerts, and shows alerts while the app is open.
    private func handleNotificationTaps() {
        let delegate = NotificationDelegate { [library, router] showID in
            if let show = library.trackedShow(id: showID) { router.open(show) }
        }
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

    init(openShow: @escaping @MainActor @Sendable (Int) -> Void) {
        self.openShow = openShow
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
        await openShow(showID)
    }
}

#if DEBUG
    /// Launch arguments understood by debug builds, used by the UI tests.
    enum LaunchArgument {
        /// Use an in-memory store, the offline sample catalog and in-memory notifications.
        static let uiTesting = "-ui-testing"
        /// Start with the sample shows already tracked.
        static let seedLibrary = "-seed-library"
    }

    extension AppDependencies {
        /// Dependencies backed by an in-memory store and made-up shows, for previews and UI tests.
        static func makeSample(seeded: Bool) throws -> AppDependencies {
            let catalog = SampleCatalog()
            let defaultsSuite = "TvTracker.sample"
            let defaults = UserDefaults(suiteName: defaultsSuite) ?? .standard
            defaults.removePersistentDomain(forName: defaultsSuite)
            let dependencies = AppDependencies(
                modelContainer: try TrackerStore.makeContainer(inMemory: true),
                catalog: catalog,
                notificationCenter: InMemoryNotificationCenter(),
                defaults: defaults,
                networkLog: .sample()
            )
            if seeded {
                let context = dependencies.modelContainer.mainContext
                for details in catalog.allShows {
                    let seed = SampleCatalog.seededStatus(forShowID: details.id)
                    let addedAt = Calendar.current.date(byAdding: .year, value: -seed.yearsAgo, to: .now) ?? .now
                    let show = TrackedShow(details: details, status: seed.status, addedAt: addedAt)
                    show.recommendedBy = seed.recommendedBy
                    show.lastRefreshedAt = .now
                    context.insert(show)
                }
                try context.save()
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
