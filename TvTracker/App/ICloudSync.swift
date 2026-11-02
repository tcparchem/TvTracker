import CloudKit
import CoreData
import Observation
import TrackerKit

/// Whether the library syncs through iCloud, whether the user's iCloud account allows it, and when it
/// last synced.
@Observable
final class ICloudSync {
    enum Status: Equatable {
        /// This build keeps data on the device only, such as with sample data.
        case off
        case checking
        case syncing
        case noAccount
        /// Parental controls or device management block iCloud.
        case restricted
        case unavailable
    }

    static let lastSyncDateKey = "iCloud.lastSyncDate"

    let isEnabled: Bool
    private(set) var status: Status
    private(set) var activity: SyncActivity
    /// `true` while a sync the user asked for is running.
    private(set) var isRequestingSync = false

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var observation: Task<Void, Never>?

    init(isEnabled: Bool, defaults: UserDefaults = .standard) {
        self.isEnabled = isEnabled
        self.defaults = defaults
        status = isEnabled ? .checking : .off
        activity = SyncActivity(lastSyncDate: defaults.object(forKey: Self.lastSyncDateKey) as? Date)
        if isEnabled { observeSyncEvents() }
    }

    var isSyncing: Bool { isRequestingSync || activity.isSyncing }

    /// Asks CloudKit for the account status. Call on launch and when the iCloud account changes.
    func refreshStatus() async {
        guard isEnabled else { return }
        let container = CKContainer(identifier: TrackerStore.iCloudContainerIdentifier)
        do {
            status =
                switch try await container.accountStatus() {
                case .available: .syncing
                case .noAccount: .noAccount
                case .restricted: .restricted
                case .couldNotDetermine, .temporarilyUnavailable: .unavailable
                @unknown default: .unavailable
                }
        } catch {
            status = .unavailable
        }
    }

    /// Saves pending changes, which starts an upload, and refreshes every show. Downloads from other
    /// devices arrive by push notification; SwiftData has no way to request one.
    func syncNow(library: ShowLibrary) async {
        guard isEnabled, !isRequestingSync else { return }
        isRequestingSync = true
        defer { isRequestingSync = false }
        await refreshStatus()
        await library.refreshShows(force: true)
        library.mergeDuplicates()
    }

    /// Follows the sync events SwiftData reports through Core Data's CloudKit integration.
    private func observeSyncEvents() {
        observation = Task { [weak self] in
            let events = NotificationCenter.default.notifications(
                named: NSPersistentCloudKitContainer.eventChangedNotification
            )
            for await notification in events {
                guard
                    let event = notification.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                        as? NSPersistentCloudKitContainer.Event
                else { continue }
                self?.record(event)
            }
        }
    }

    private func record(_ event: NSPersistentCloudKitContainer.Event) {
        let kind: SyncActivity.EventKind =
            switch event.type {
            case .import: .import
            case .export: .export
            default: .setup
            }
        activity.record(
            id: event.identifier,
            kind: kind,
            endDate: event.endDate,
            succeeded: event.succeeded,
            errorMessage: event.error?.localizedDescription
        )
        defaults.set(activity.lastSyncDate, forKey: Self.lastSyncDateKey)
    }
}
