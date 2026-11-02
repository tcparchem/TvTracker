import Foundation
import SwiftData
import Testing

@testable import TrackerKit

@Suite("iCloud compatibility")
struct CloudKitCompatibilityTests {
    /// CloudKit sync fails at launch if the schema has a unique constraint or a property without a
    /// default value. Catch that here instead.
    @Test func currentSchemaMeetsCloudKitRules() throws {
        let entity = try #require(TrackerStore.currentSchema.entities.first { $0.name == "TrackedShow" })

        #expect(entity.uniquenessConstraints.isEmpty, "CloudKit doesn't support unique constraints")
        for attribute in entity.attributes {
            #expect(
                attribute.isOptional || attribute.defaultValue != nil,
                "\(attribute.name) needs a default value or must be optional"
            )
        }
        #expect(TrackerStore.currentSchema.entities.count == 1)
    }
}

@MainActor
@Suite("Duplicate merging")
struct DuplicateMergingTests {
    private let container: ModelContainer
    private let library: ShowLibrary
    private let now = Date.iso("2026-11-01T12:00:00Z")

    init() throws {
        container = try TrackerStore.makeContainer(inMemory: true)
        let now = now
        library = ShowLibrary(modelContext: container.mainContext, catalog: StubCatalog(), now: { now })
    }

    @discardableResult
    private func insert(
        id: Int = 1,
        addedDaysAgo: Double,
        syncKey: String,
        status: WatchStatus = .watching,
        watched: [Int] = []
    ) -> TrackedShow {
        let show = TrackedShow(
            details: .sample(id: id), status: status, addedAt: now.addingTimeInterval(-addedDaysAgo * 86_400))
        show.syncKey = syncKey
        show.watchedEpisodeIDs = watched
        container.mainContext.insert(show)
        return show
    }

    private func allShows() throws -> [TrackedShow] {
        try container.mainContext.fetch(FetchDescriptor<TrackedShow>())
    }

    @Test func keepsTheEarliestAddedCopyAndCombinesProgress() throws {
        let original = insert(addedDaysAgo: 5, syncKey: "b", watched: [1, 2])
        let copy = insert(addedDaysAgo: 1, syncKey: "a", watched: [2, 3])
        copy.recommendedBy = "Sam"

        #expect(library.trackedShow(id: 1) === original)
        #expect(library.mergeDuplicates() == 1)

        let shows = try allShows()
        #expect(shows.count == 1)
        #expect(shows.first === original)
        #expect(original.watchedEpisodeIDs == [1, 2, 3])
        #expect(original.recommendedBy == "Sam")
    }

    @Test func sameAddDateFallsBackToTheSyncKey() throws {
        insert(addedDaysAgo: 1, syncKey: "zebra")
        let kept = insert(addedDaysAgo: 1, syncKey: "apple")

        library.mergeDuplicates()

        #expect(try allShows().map(\.syncKey) == ["apple"])
        #expect(try allShows().first === kept)
    }

    @Test func latestStatusChangeAndAlertOptOutWin() throws {
        let kept = insert(addedDaysAgo: 5, syncKey: "a", status: .watching)
        let copy = insert(addedDaysAgo: 1, syncKey: "b", status: .watching)
        copy.setWatchStatus(.watched, at: now)
        copy.notificationsEnabled = false

        library.mergeDuplicates()

        #expect(kept.watchStatus == .watched)
        #expect(kept.statusChangedAt == now)
        #expect(!kept.notificationsEnabled)
    }

    @Test func differentShowsAreLeftAlone() throws {
        insert(id: 1, addedDaysAgo: 1, syncKey: "a")
        insert(id: 2, addedDaysAgo: 1, syncKey: "b")

        #expect(library.mergeDuplicates() == 0)
        #expect(try allShows().count == 2)
    }

    @Test func newShowsGetDistinctSyncKeys() {
        let first = TrackedShow(details: .sample(id: 1), status: .watching, addedAt: now)
        let second = TrackedShow(details: .sample(id: 2), status: .watching, addedAt: now)

        #expect(!first.syncKey.isEmpty)
        #expect(first.syncKey != second.syncKey)
    }

    @Test func plansFromBothCopiesAreKept() throws {
        let kept = insert(addedDaysAgo: 5, syncKey: "a")
        let copy = insert(addedDaysAgo: 1, syncKey: "b")
        let episode = Episode.sample(id: 1, airstamp: now)
        let other = Episode.sample(id: 2, airstamp: now)
        kept.watchPlans = [WatchPlan(episode: episode, date: now)]
        copy.watchPlans = [
            WatchPlan(episode: episode, date: now.addingTimeInterval(60)), WatchPlan(episode: other, date: now),
        ]

        library.mergeDuplicates()

        #expect(kept.watchPlans.map(\.episodeID).sorted() == [1, 2])
        #expect(kept.watchPlan(forEpisode: 1)?.date == now, "The kept record's plan wins for the same episode")
    }
}
