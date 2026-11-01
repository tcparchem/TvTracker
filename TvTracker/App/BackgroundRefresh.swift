import BackgroundTasks
import OSLog

/// Periodic background refresh, so alerts stay accurate when schedules change between launches.
enum BackgroundRefresh {
    /// Must match `BGTaskSchedulerPermittedIdentifiers` in Info.plist.
    static let taskIdentifier = "com.trevor.TvTracker.refresh"

    private static let logger = Logger(subsystem: "TvTracker", category: "BackgroundRefresh")

    /// Asks iOS to run the refresh task in a few hours. iOS decides the exact time.
    static func schedule() async {
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = .now.addingTimeInterval(6 * 60 * 60)
        do {
            try await BGTaskScheduler.shared.submitTaskRequest(request)
        } catch {
            // Expected in the simulator and when Background App Refresh is turned off.
            logger.notice("Couldn't schedule background refresh: \(error.localizedDescription)")
        }
    }
}
