import Foundation

/// What iCloud sync is doing, built from the sync events that CloudKit reports.
public struct SyncActivity: Equatable, Sendable {
    public enum EventKind: Sendable {
        /// Preparing the iCloud database. Doesn't move any data.
        case setup
        /// Downloading changes from other devices.
        case `import`
        /// Uploading this device's changes.
        case export
    }

    /// When an upload or download last finished successfully.
    public private(set) var lastSyncDate: Date?
    /// Why the most recent sync failed, cleared by the next success.
    public private(set) var lastErrorMessage: String?
    private var running: Set<UUID> = []

    public init(lastSyncDate: Date? = nil) {
        self.lastSyncDate = lastSyncDate
    }

    /// `true` while any sync event is running.
    public var isSyncing: Bool { !running.isEmpty }

    /// Records a sync event. Events are reported once when they start (no `endDate`) and again
    /// when they finish.
    public mutating func record(
        id: UUID,
        kind: EventKind,
        endDate: Date?,
        succeeded: Bool,
        errorMessage: String?
    ) {
        guard let endDate else {
            running.insert(id)
            return
        }
        running.remove(id)
        if succeeded {
            lastErrorMessage = nil
            if kind != .setup { lastSyncDate = max(lastSyncDate ?? endDate, endDate) }
        } else {
            lastErrorMessage = errorMessage
        }
    }
}
