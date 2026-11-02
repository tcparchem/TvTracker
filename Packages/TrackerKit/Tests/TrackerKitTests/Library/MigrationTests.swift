import Foundation
import SwiftData
import Testing

@testable import TrackerKit

@MainActor
@Suite("Store migration")
struct MigrationTests {
    @Test func versionOneStoreMigratesAndRefetchesEpisodes() throws {
        let directory = URL.temporaryDirectory.appending(path: "MigrationTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "TvTracker.store")

        do {
            let schema = Schema(versionedSchema: SchemaV1.self)
            let container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
            )
            let show = SchemaV1.TrackedShow(showID: 5, name: "Old Show", watchStatusRawValue: "watched", addedAt: .now)
            show.customPlatformName = "Plex"
            show.lastRefreshedAt = .now
            container.mainContext.insert(show)
            try container.mainContext.save()
        }

        let container = try TrackerStore.makeContainer(url: url)
        let shows = try container.mainContext.fetch(FetchDescriptor<TrackedShow>())

        let show = try #require(shows.first)
        #expect(shows.count == 1)
        #expect(show.showID == 5)
        #expect(show.name == "Old Show")
        #expect(show.watchStatus == .watched)
        #expect(show.customPlatformName == "Plex")
        #expect(show.episodes.isEmpty)
        #expect(show.notificationsEnabled)
        #expect(show.lastRefreshedAt == nil, "Migrated shows refetch to load their episodes")
    }

    @Test func versionTwoStoreMigratesAndKeepsAlertSettings() throws {
        let directory = URL.temporaryDirectory.appending(path: "MigrationTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "TvTracker.store")
        let episode = Episode.sample(id: 9, airstamp: .iso("2026-11-06T02:00:00Z"))

        do {
            let schema = Schema(versionedSchema: SchemaV2.self)
            let container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
            )
            let show = SchemaV2.TrackedShow(showID: 8, name: "Kept", watchStatusRawValue: "watching", addedAt: .now)
            show.notificationsEnabled = false
            show.episodes = [episode]
            show.lastRefreshedAt = .now
            container.mainContext.insert(show)
            try container.mainContext.save()
        }

        let container = try TrackerStore.makeContainer(url: url)
        let show = try #require(try container.mainContext.fetch(FetchDescriptor<TrackedShow>()).first)

        #expect(show.name == "Kept")
        #expect(show.watchStatus == .watching)
        #expect(!show.notificationsEnabled)
        #expect(show.episodes == [episode])
        #expect(show.seasons.isEmpty)
        #expect(show.imdbID == nil)
        #expect(show.recommendedBy == nil)
        #expect(show.lastRefreshedAt == nil, "Migrated shows refetch to load their seasons")
    }

    @Test func versionThreeStoreMigratesAndFillsInFinishedShows() throws {
        let directory = URL.temporaryDirectory.appending(path: "MigrationTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "TvTracker.store")

        do {
            let schema = Schema(versionedSchema: SchemaV3.self)
            let container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
            )
            for (id, status) in [(1, "watched"), (2, "watching")] {
                let show = SchemaV3.TrackedShow(
                    showID: id,
                    name: "Show \(id)",
                    watchStatusRawValue: status,
                    addedAt: .now
                )
                show.recommendedBy = "Sam"
                show.lastRefreshedAt = .now
                container.mainContext.insert(show)
            }
            try container.mainContext.save()
        }

        let container = try TrackerStore.makeContainer(url: url)
        let shows = try container.mainContext.fetch(
            FetchDescriptor<TrackedShow>(sortBy: [SortDescriptor(\.showID)])
        )

        #expect(shows.map(\.showID) == [1, 2])
        #expect(shows.allSatisfy { $0.recommendedBy == "Sam" && $0.watchedEpisodeIDs.isEmpty })
        #expect(shows.allSatisfy { $0.lastRefreshedAt == nil }, "Shows refetch to load every episode")
        #expect(shows[0].marksAiredEpisodesWatchedOnRefresh, "Finished shows get their episodes marked")
        #expect(!shows[1].marksAiredEpisodesWatchedOnRefresh)
    }

    @Test func versionFourStoreBecomesCloudKitCompatible() throws {
        let directory = URL.temporaryDirectory.appending(path: "MigrationTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "TvTracker.store")

        do {
            let schema = Schema(versionedSchema: SchemaV4.self)
            let container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
            )
            for id in 1...2 {
                let show = SchemaV4.TrackedShow(
                    showID: id, name: "Show \(id)", watchStatusRawValue: "watching", addedAt: .now)
                show.watchedEpisodeIDs = [10, 11]
                show.lastRefreshedAt = .now
                container.mainContext.insert(show)
            }
            try container.mainContext.save()
        }

        let container = try TrackerStore.makeContainer(url: url)
        let shows = try container.mainContext.fetch(FetchDescriptor<TrackedShow>(sortBy: [SortDescriptor(\.showID)]))

        #expect(shows.map(\.showID) == [1, 2])
        #expect(shows.allSatisfy { $0.watchedEpisodeIDs == [10, 11] }, "Progress survives")
        #expect(shows.allSatisfy { !$0.syncKey.isEmpty })
        #expect(Set(shows.map(\.syncKey)).count == 2, "Each show gets its own sync key")
        #expect(shows.allSatisfy { $0.lastRefreshedAt != nil }, "No refetch is necessary")
    }

    @Test func versionFiveStoreGainsWatchPlans() throws {
        let directory = URL.temporaryDirectory.appending(path: "MigrationTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "TvTracker.store")

        do {
            let schema = Schema(versionedSchema: SchemaV5.self)
            let container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
            )
            let show = SchemaV5.TrackedShow(showID: 3, name: "Kept", watchStatusRawValue: "watching", addedAt: .now)
            show.watchedEpisodeIDs = [1]
            container.mainContext.insert(show)
            try container.mainContext.save()
        }

        let container = try TrackerStore.makeContainer(url: url)
        let show = try #require(try container.mainContext.fetch(FetchDescriptor<TrackedShow>()).first)

        #expect(show.name == "Kept")
        #expect(show.watchedEpisodeIDs == [1])
        #expect(show.watchPlans.isEmpty)
        #expect(!show.syncKey.isEmpty)
    }
}
