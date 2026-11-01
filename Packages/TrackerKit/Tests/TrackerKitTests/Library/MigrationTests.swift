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
}
