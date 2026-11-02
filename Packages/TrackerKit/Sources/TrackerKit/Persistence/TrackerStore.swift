import Foundation
import SwiftData

public enum TrackerMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] {
        [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self, SchemaV5.self, SchemaV6.self]
    }
    public static var stages: [MigrationStage] {
        [migrateV1toV2, migrateV2toV3, migrateV3toV4, migrateV4toV5, migrateV5toV6]
    }

    /// Adds season episodes and per-show alerts. Existing shows are marked as never refreshed so
    /// their episodes load on the next launch.
    static var migrateV1toV2: MigrationStage {
        .custom(
            fromVersion: SchemaV1.self,
            toVersion: SchemaV2.self,
            willMigrate: nil,
            didMigrate: { context in
                for show in try context.fetch(FetchDescriptor<SchemaV2.TrackedShow>()) {
                    show.lastRefreshedAt = nil
                }
                try context.save()
            }
        )
    }
}

extension TrackerMigrationPlan {
    /// Adds seasons, the IMDb identifier and recommendations. Existing shows are marked as never
    /// refreshed so their seasons load on the next launch.
    static var migrateV2toV3: MigrationStage {
        .custom(
            fromVersion: SchemaV2.self,
            toVersion: SchemaV3.self,
            willMigrate: nil,
            didMigrate: { context in
                for show in try context.fetch(FetchDescriptor<SchemaV3.TrackedShow>()) {
                    show.lastRefreshedAt = nil
                }
                try context.save()
            }
        )
    }

    /// Adds watched episodes. Every show is refetched to load its full episode list, and shows the
    /// user already finished get every aired episode marked watched once that list arrives.
    static var migrateV3toV4: MigrationStage {
        .custom(
            fromVersion: SchemaV3.self,
            toVersion: SchemaV4.self,
            willMigrate: nil,
            didMigrate: { context in
                for show in try context.fetch(FetchDescriptor<SchemaV4.TrackedShow>()) {
                    show.lastRefreshedAt = nil
                    show.marksAiredEpisodesWatchedOnRefresh = show.watchStatusRawValue == WatchStatus.watched.rawValue
                }
                try context.save()
            }
        )
    }

    /// Makes the store compatible with CloudKit: drops the unique constraint and gives each show a
    /// sync key.
    static var migrateV4toV5: MigrationStage {
        .custom(
            fromVersion: SchemaV4.self,
            toVersion: SchemaV5.self,
            willMigrate: nil,
            didMigrate: { context in
                for show in try context.fetch(FetchDescriptor<SchemaV5.TrackedShow>()) where show.syncKey.isEmpty {
                    show.syncKey = UUID().uuidString
                }
                try context.save()
            }
        )
    }

    /// Adds watch plans. Only a new property with a default, so no data changes.
    static var migrateV5toV6: MigrationStage {
        .lightweight(fromVersion: SchemaV5.self, toVersion: SchemaV6.self)
    }
}

/// Builds the app's SwiftData container. The app syncs it through the user's private iCloud
/// database; previews and tests keep it local.
public enum TrackerStore {
    public static var currentSchema: Schema { Schema(versionedSchema: SchemaV6.self) }

    /// The CloudKit container in the app's entitlements.
    public static let iCloudContainerIdentifier = "iCloud.com.trevor.TvTracker"

    /// - Parameters:
    ///   - inMemory: Keeps the store in memory only, for previews and tests.
    ///   - url: A custom store location; `nil` uses the app's default location.
    ///   - syncsWithICloud: Mirrors the store to the user's private iCloud database. The app must have
    ///     the iCloud entitlement. Without an iCloud account, the store works locally until one is
    ///     added.
    public static func makeContainer(
        inMemory: Bool = false,
        url: URL? = nil,
        syncsWithICloud: Bool = false
    ) throws -> ModelContainer {
        let database: ModelConfiguration.CloudKitDatabase =
            syncsWithICloud && !inMemory ? .private(iCloudContainerIdentifier) : .none
        let configuration =
            if let url {
                ModelConfiguration(schema: currentSchema, url: url, cloudKitDatabase: database)
            } else {
                ModelConfiguration(
                    "TvTracker",
                    schema: currentSchema,
                    isStoredInMemoryOnly: inMemory,
                    allowsSave: true,
                    groupContainer: .none,
                    cloudKitDatabase: database
                )
            }
        return try ModelContainer(
            for: currentSchema,
            migrationPlan: TrackerMigrationPlan.self,
            configurations: configuration
        )
    }
}
