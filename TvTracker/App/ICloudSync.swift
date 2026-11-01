import CloudKit
import Observation
import TrackerKit

/// Whether the library syncs through iCloud, and whether the user's iCloud account allows it.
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

    let isEnabled: Bool
    private(set) var status: Status

    init(isEnabled: Bool) {
        self.isEnabled = isEnabled
        status = isEnabled ? .checking : .off
    }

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
}
