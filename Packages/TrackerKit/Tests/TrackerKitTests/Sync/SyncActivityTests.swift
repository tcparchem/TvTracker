import Foundation
import Testing

@testable import TrackerKit

@Suite("Sync activity")
struct SyncActivityTests {
    private let now = Date.iso("2026-11-01T12:00:00Z")

    @Test func eventsAreRunningUntilTheyFinish() {
        var activity = SyncActivity()
        let id = UUID()

        activity.record(id: id, kind: .export, endDate: nil, succeeded: false, errorMessage: nil)
        #expect(activity.isSyncing)
        #expect(activity.lastSyncDate == nil)

        activity.record(id: id, kind: .export, endDate: now, succeeded: true, errorMessage: nil)
        #expect(!activity.isSyncing)
        #expect(activity.lastSyncDate == now)
    }

    @Test func onlyUploadsAndDownloadsCountAsSyncs() {
        var activity = SyncActivity()

        activity.record(id: UUID(), kind: .setup, endDate: now, succeeded: true, errorMessage: nil)

        #expect(activity.lastSyncDate == nil, "Setup doesn't move data")
    }

    @Test func failuresKeepTheLastGoodSync() {
        var activity = SyncActivity(lastSyncDate: now)

        activity.record(
            id: UUID(), kind: .import, endDate: now.addingTimeInterval(60), succeeded: false,
            errorMessage: "Network unavailable")
        #expect(activity.lastSyncDate == now)
        #expect(activity.lastErrorMessage == "Network unavailable")

        activity.record(
            id: UUID(), kind: .import, endDate: now.addingTimeInterval(120), succeeded: true, errorMessage: nil)
        #expect(activity.lastErrorMessage == nil)
        #expect(activity.lastSyncDate == now.addingTimeInterval(120))
    }

    @Test func anOlderEventDoesNotMoveTheSyncTimeBack() {
        var activity = SyncActivity(lastSyncDate: now)

        activity.record(
            id: UUID(), kind: .export, endDate: now.addingTimeInterval(-600), succeeded: true, errorMessage: nil)

        #expect(activity.lastSyncDate == now)
    }

    @Test func overlappingEventsKeepSyncingUntilAllFinish() {
        var activity = SyncActivity()
        let upload = UUID()
        let download = UUID()

        activity.record(id: upload, kind: .export, endDate: nil, succeeded: false, errorMessage: nil)
        activity.record(id: download, kind: .import, endDate: nil, succeeded: false, errorMessage: nil)
        activity.record(id: upload, kind: .export, endDate: now, succeeded: true, errorMessage: nil)

        #expect(activity.isSyncing)
        activity.record(id: download, kind: .import, endDate: now, succeeded: true, errorMessage: nil)
        #expect(!activity.isSyncing)
    }
}
